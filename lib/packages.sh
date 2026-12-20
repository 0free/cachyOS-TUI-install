#!/usr/bin/env bash
# lib/packages.sh — stage 2: kernel, desktop, package-list resolution & editing
#
# Resolves packages from the .txt files shipped in the repo's packages/ dir:
#
#   base.txt            always
#   filesystem.txt      always
#   noctalia.txt        DESKTOP_CHOICE = noctalia | both
#   cuarzo.txt          DESKTOP_CHOICE = cuarzo   | both
#   cuarzo-dynamic.txt  DESKTOP_CHOICE = cuarzo   | both  (auto-refreshed cz-*)
#   extra.txt           always
#
# Data-partition userspace tools are added inline here, because the repo does
# not ship data-*.txt files:
#
#   DATA_FS=none   → nothing
#   DATA_FS=ntfs   → ntfs-3g
#   DATA_FS=exfat  → exfatprogs
#   DATA_FS=ext4   → nothing  (e2fsprogs is already in base.txt)
#
# Requires: PKG_DIR (from lib/common.sh), ROOT_FS / DATA_FS / DESKTOP_CHOICE /
#           KERNEL_PKG (from state), and read_pkg_file() (from lib/common.sh).

# ---------------------------------------------------------------------------
# collect_packages → prints the resolved, deduped package list to stdout
# ---------------------------------------------------------------------------
collect_packages() {
  [[ -n "${ROOT_FS:-}" ]]        || die "Run partitions stage first."
  [[ -n "${DESKTOP_CHOICE:-}" ]] || die "Run packages stage first."
  [[ -n "${KERNEL_PKG:-}" ]]     || die "Run packages stage first."
  [[ -d "$PKG_DIR" ]]            || die "Missing packages directory: $PKG_DIR"

  # --- which files to read (actual repo filenames)
  local -a files=(
    "$PKG_DIR/base.txt"
    "$PKG_DIR/filesystem.txt"
  )

  case "$DESKTOP_CHOICE" in
    noctalia)
      files+=("$PKG_DIR/noctalia.txt")
      ;;
    cuarzo)
      files+=("$PKG_DIR/cuarzo.txt" "$PKG_DIR/cuarzo-dynamic.txt")
      ;;
    both)
      files+=("$PKG_DIR/noctalia.txt" "$PKG_DIR/cuarzo.txt" "$PKG_DIR/cuarzo-dynamic.txt")
      ;;
    *)
      die "Unknown DESKTOP_CHOICE: $DESKTOP_CHOICE"
      ;;
  esac

  files+=("$PKG_DIR/extra.txt")

  # --- fail loudly on any missing file (a silent skip ships a broken system)
  local f
  for f in "${files[@]}"; do
    [[ -f "$f" ]] || die "Missing package file: $f"
  done

  # --- collect from all files
  local -a pkgs=()
  local p
  for f in "${files[@]}"; do
    while IFS= read -r p; do
      [[ -n "$p" ]] && pkgs+=("$p")
    done < <(read_pkg_file "$f")
  done

  # --- data-partition tools, injected inline
  case "${DATA_FS:-none}" in
    none)  ;;
    ntfs)  pkgs+=(ntfs-3g) ;;
    exfat) pkgs+=(exfatprogs) ;;
    ext4)  ;;   # e2fsprogs already covered by base.txt
    *) die "Unknown DATA_FS: $DATA_FS" ;;
  esac

  # --- kernel + headers always required
  pkgs+=("$KERNEL_PKG" "${KERNEL_PKG}-headers")

  printf '%s\n' "${pkgs[@]}" | sort -u
}

# ---------------------------------------------------------------------------
# stage_edit_package_files — pick a txt file and edit it via the picker
# ---------------------------------------------------------------------------
stage_edit_package_files() {
  while true; do
    local -a choices=()
    local f base n
    for f in "$PKG_DIR"/*.txt; do
      [[ -f "$f" ]] || continue
      base=$(basename "$f")
      n=$(read_pkg_file "$f" | wc -l)
      choices+=("$base" "$n package(s)")
    done
    choices+=("BACK" "Return to previous menu")

    local pick
    pick=$(dialog --title "Package files" \
                  --menu "Pick a file to edit (fzf picker inside)" \
                  24 78 16 "${choices[@]}" 3>&1 1>&2 2>&3) || return
    [[ "$pick" == BACK ]] && return
    "$SCRIPT_DIR/cachyos-pkg-select.sh" "$PKG_DIR/$pick" menu
  done
}

# ---------------------------------------------------------------------------
# show_resolved_packages — preview the union before install
# ---------------------------------------------------------------------------
show_resolved_packages() {
  local preview
  if ! preview=$(collect_packages); then
    tui_msg "Packages" "Could not resolve package set — see $LOG"
    return
  fi
  local total
  total=$(printf '%s\n' "$preview" | grep -c .)
  dialog --title "Resolved package set ($total total)" \
         --scrollbar \
         --msgbox "$(printf '%s\n' "$preview" | head -400)" 24 90
}

# ---------------------------------------------------------------------------
# stage_packages — pick kernel + desktop, refresh Cuarzo if needed
# ---------------------------------------------------------------------------
stage_packages() {
  require_root
  load_state

  KERNEL_PKG=$(tui_menu "Kernel" "Select kernel package" \
      linux-cachyos       "CachyOS default (BORE, sched-ext)" \
      linux-cachyos-bore  "BORE scheduler" \
      linux-cachyos-eevdf "EEVDF (upstream fair)" \
      linux-cachyos-rc    "Release candidate" \
      linux-cachyos-lts   "LTS" \
      linux               "Upstream Arch kernel") || return 1

  DESKTOP_CHOICE=$(tui_menu "Desktop" "Select Wayland desktop stack" \
      noctalia "Umbriel + Noctalia shell + Noctalia greeter + Luciole" \
      cuarzo   "Cuarzo desktop + all cz-* apps" \
      both     "Both Noctalia and Cuarzo stacks") || return 1

  if [[ "$DESKTOP_CHOICE" == cuarzo || "$DESKTOP_CHOICE" == both ]]; then
    if tui_yesno "Cuarzo repo" \
      "Enable home_cuarzo_Arch and refresh cuarzo-dynamic.txt now?"; then
      refresh_cuarzo_dynamic || warn "Cuarzo refresh failed — continuing anyway"
    fi
  fi

  save_state KERNEL_PKG DESKTOP_CHOICE

  if tui_yesno "Edit packages" \
    "Open the package-file editor before finishing?"; then
    stage_edit_package_files
  fi

  show_resolved_packages
}