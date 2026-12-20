#!/usr/bin/env bash
# install.sh — bootstrap for the CachyOS TUI installer
#
# Downloads the full installer (lib/, packages/, scripts) from GitHub
# into a temporary directory and runs the main TUI installer.
#
# Usage (from the CachyOS live ISO):
#   curl -fsSL https://raw.githubusercontent.com/0free/cachyOS-TUI-install/main/install.sh | bash
#   or
#   sudo ./install.sh
#
# The repo is fetched as a tarball, so git is not required.

set -Eeuo pipefail

REPO="0free/cachyOS-TUI-install"
BRANCH="${BRANCH:-main}"
TARBALL_URL="https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz"
TMP_DIR=""

# ---------- helpers ---------------------------------------------------------
info() { printf '[install] %s\n' "$*"; }
die()  { printf '[install] ERROR: %s\n' "$*" >&2; exit 1; }

cleanup() {
  [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]] && rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# ---------- sanity checks ---------------------------------------------------
[[ ${EUID:-$(id -u)} -eq 0 ]] || die "Run as root (sudo ./install.sh)."
[[ -d /sys/firmware/efi ]]     || die "Boot the live ISO in UEFI mode."

# The live ISO should have curl and tar, but check anyway.
for cmd in curl tar; do
  command -v "$cmd" >/dev/null 2>&1 || die "Missing required command: $cmd"
done

# ---------- download --------------------------------------------------------
info "Downloading installer from ${TARBALL_URL}"
TMP_DIR=$(mktemp -d /tmp/cachyos-tui.XXXXXX)

curl -fsSL "$TARBALL_URL" -o "$TMP_DIR/repo.tar.gz" \
  || die "Failed to download the installer archive."

info "Extracting…"
tar -xzf "$TMP_DIR/repo.tar.gz" -C "$TMP_DIR" \
  || die "Failed to extract the installer archive."

# The archive contains a single top-level directory: cachyOS-TUI-install-<branch>
SRC_DIR=$(find "$TMP_DIR" -maxdepth 1 -type d -name 'cachyOS-TUI-install-*' | head -n1)
[[ -n "$SRC_DIR" && -d "$SRC_DIR" ]] || die "Could not locate the extracted installer directory."

# Ensure scripts are executable.
chmod +x "$SRC_DIR"/*.sh 2>/dev/null || true

# ---------- run -------------------------------------------------------------
info "Launching the CachyOS TUI installer…"
cd "$SRC_DIR"
exec ./cachyos-tui-install.sh