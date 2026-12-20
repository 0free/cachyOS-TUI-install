#!/usr/bin/env bash
# lib/common.sh — logging, state, requirements, package-file helpers, Cuarzo repo

set -Eeuo pipefail
export LC_ALL=C

LOG="${LOG:-/tmp/cachyos-tui-install.log}"
STATE="${STATE:-/tmp/cachyos-tui-install.state}"
SCRIPT_DIR="${SCRIPT_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
PKG_DIR="${PKG_DIR:-$SCRIPT_DIR/packages}"

# ---------- logging ---------------------------------------------------------
log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$LOG"; }
info() { log "INFO: $*"; }
warn() { log "WARN: $*" >&2; }
die()  { log "ERROR: $*" >&2; exit 1; }

# ---------- requirements ----------------------------------------------------
require_root()   { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "Run as root."; }
require_uefi()   { [[ -d /sys/firmware/efi ]]     || die "Boot live ISO in UEFI mode."; }
require_live()   { command -v pacstrap >/dev/null 2>&1 || die "Run from the CachyOS live ISO."; }

ensure_tui() {
  local -a need=()
  command -v dialog  >/dev/null 2>&1 || need+=(dialog)
  command -v fzf     >/dev/null 2>&1 || need+=(fzf)
  command -v curl    >/dev/null 2>&1 || need+=(curl)
  command -v gpg     >/dev/null 2>&1 || need+=(gnupg)
  command -v openssl >/dev/null 2>&1 || need+=(openssl)
  (( ${#need[@]} )) || return 0
  info "Installing TUI dependencies: ${need[*]}"
  pacman -Sy --noconfirm --needed "${need[@]}" >>"$LOG" 2>&1 \
    || die "Could not install TUI dependencies."
}

# ---------- state -----------------------------------------------------------
save_state() {
  local out="$STATE"
  : >"$out"
  local v
  for v in "$@"; do
    [[ -v "$v" ]] && printf '%s=%q\n' "$v" "${!v}" >>"$out"
  done
  chmod 600 "$out" 2>/dev/null || true
}
load_state() { [[ -f "$STATE" ]] && source "$STATE" || true; }

# ---------- package list file helpers ---------------------------------------

# read_pkg_file <file>  → one package per line, comments/blank stripped
read_pkg_file() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  awk '
    { sub(/[[:space:]]*#.*$/, "") }
    /^[[:space:]]*$/ { next }
    { gsub(/[[:space:]]+$/, ""); print }
  ' "$file"
}

# read_all_pkg_files <files...>  → deduped union
read_all_pkg_files() {
  local -a pkgs=()
  local f p
  for f in "$@"; do
    while IFS= read -r p; do pkgs+=("$p"); done < <(read_pkg_file "$f")
  done
  (( ${#pkgs[@]} )) && printf '%s\n' "${pkgs[@]}" | sort -u
}

# pkg_file_add <file> <pkg...> — append preserving comments, dedup
pkg_file_add() {
  local file="$1"; shift
  (( $# )) || return 0
  [[ -f "$file" ]] || { touch "$file"; chmod 644 "$file"; }
  local tmp; tmp=$(mktemp)
  cat "$file" >"$tmp" 2>/dev/null || true
  printf '%s\n' "$@" >>"$tmp"
  local -A seen=(); local -a out=(); local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "${line// }" ]]; then
      out+=("$line")
    else
      local t="${line#"${line%%[![:space:]]*}"}"
      t="${t%"${t##*[![:space:]]}"}"
      [[ -v seen["$t"] ]] && continue
      seen["$t"]=1; out+=("$t")
    fi
  done <"$tmp"
  printf '%s\n' "${out[@]}" >"$file"
  rm -f "$tmp"
}

# pkg_file_remove <file> <pkg...> — drop entries preserving comments
pkg_file_remove() {
  local file="$1"; shift
  (( $# )) || return 0
  local -A drop=(); local p
  for p in "$@"; do drop["$p"]=1; done
  local tmp; tmp=$(mktemp)
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "${line// }" ]]; then
      printf '%s\n' "$line" >>"$tmp"
    else
      local t="${line#"${line%%[![:space:]]*}"}"
      t="${t%"${t##*[![:space:]]}"}"
      [[ -v drop["$t"] ]] && continue
      printf '%s\n' "$line" >>"$tmp"
    fi
  done <"$file"
  mv "$tmp" "$file"
}

# ---------- Cuarzo repo -----------------------------------------------------

enable_cuarzo_repo() {
  local url="https://download.opensuse.org/repositories/home:/cuarzo/Arch/x86_64/home_cuarzo_Arch.key"
  local keyfile fp
  keyfile=$(mktemp)
  curl -fsSL "$url" -o "$keyfile" || die "Could not download Cuarzo key."
  fp=$(
    gpg --quiet --with-colons --import-options show-only \
        --import --fingerprint "$keyfile" 2>/dev/null \
      | awk -F: '$1 == "fpr" { print $10; exit }'
  )
  [[ -n "$fp" ]] || die "Could not parse Cuarzo key fingerprint."
  pacman-key --init
  pacman-key --add "$keyfile"
  pacman-key --lsign-key "$fp"
  rm -f "$keyfile"
  grep -q '^\[home_cuarzo_Arch\]' /etc/pacman.conf \
    || printf '\n[home_cuarzo_Arch]\nServer = https://download.opensuse.org/repositories/home:/cuarzo/Arch/$arch\n' \
       >> /etc/pacman.conf
  pacman -Sy --noconfirm
}

refresh_cuarzo_dynamic() {
  enable_cuarzo_repo
  local file="$PKG_DIR/desktop-cuarzo-dynamic.txt"
  {
    echo "# AUTO-GENERATED from home_cuarzo_Arch — do not hand-edit."
    echo "# Refreshed: $(date -Iseconds)"
    pacman -Slq home_cuarzo_Arch 2>/dev/null \
      | grep -E '^cz-' | grep -v -- '-debug$' | sort -u
  } >"$file"
  info "Refreshed $file ($(read_pkg_file "$file" | wc -l) packages)"
}