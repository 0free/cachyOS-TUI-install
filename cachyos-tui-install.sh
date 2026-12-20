#!/usr/bin/env bash
# cachyos-tui-install.sh — CachyOS minimal GUI TUI installer
# UEFI + GPT + swap + ext4/btrfs/XFS/ZFS/bcachefs root + optional NTFS data

set -Eeuo pipefail
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=lib/tui.sh
source "$SCRIPT_DIR/lib/tui.sh"
# shellcheck source=lib/partitions.sh
source "$SCRIPT_DIR/lib/partitions.sh"
# shellcheck source=lib/packages.sh
source "$SCRIPT_DIR/lib/packages.sh"
# shellcheck source=lib/setup.sh
source "$SCRIPT_DIR/lib/setup.sh"
# shellcheck source=lib/install.sh
source "$SCRIPT_DIR/lib/install.sh"

main_menu() {
  require_root
  ensure_tui
  require_uefi
  require_live

  while true; do
    load_state
    local choice
    choice=$(dialog --title "CachyOS TUI Installer" \
                    --menu "Minimal GUI CachyOS on UEFI + GPT" 22 78 12 \
      1 "Devices, GPT, filesystems, mounts   [${ROOT_FS:-unset}]" \
      2 "Packages (kernel / desktop / extra) [${KERNEL_PKG:-unset}/${DESKTOP_CHOICE:-unset}]" \
      3 "System configuration                [${HOSTNAME:-unset}]" \
      4 "Install (pacstrap + bootloader)" \
      5 "Refresh Cuarzo dynamic package list" \
      6 "Edit package files…" \
      7 "Quit" 3>&1 1>&2 2>&3) || exit 0

    case "$choice" in
      1) stage_partitions ;;
      2) stage_packages ;;
      3) stage_setup ;;
      4) stage_install ;;
      5) refresh_cuarzo_dynamic; tui_msg "Cuarzo" "Dynamic list refreshed." ;;
      6) stage_edit_package_files ;;
      7) exit 0 ;;
    esac
  done
}

main_menu