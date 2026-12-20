#!/usr/bin/env bash
# lib/packages.sh — stage 2: kernel, desktop, package-list file editing

# collect_packages → prints the resolved package list (deduped)
collect_packages() {
  [[ -n "${ROOT_FS:-}" ]] || die "Run partitions stage first."
  [[ -n "${DESKTOP_CHOICE:-}" ]] || die "Run packages stage first."

  local -a files=("$PKG_DIR/base.txt")
  files+=("$PKG_DIR/fs-${ROOT_FS}.txt")
  files+=("$PKG_DIR/data-${DATA_FS:-none}.txt")

  case "$DESKTOP_CHOICE" in
    noctalia) files+=("$PKG_DIR/desktop-noctalia.txt") ;;
    cuarzo)   files+=("$PKG_DIR/desktop-cuarzo.txt"
                      "$PKG_DIR/desktop-cuarzo-dynamic.txt") ;;
    both)     files+=("$PKG_DIR/desktop-noctalia.txt"
                      "$PKG_DIR/desktop-cuarzo.txt"
                      "$PKG_DIR/desktop-cuarzo-dynamic.txt") ;;
  esac
  files+=("$PKG_DIR/extra.txt")

  local -a pkgs=(); local f p
  for f in "${files[@]}"; do
    while IFS= read -r p; do [[ -n "$p" ]] && pkgs+=("$p"); done < <(read_pkg_file "$f")
  done
  pkgs+=("$KERNEL_PKG" "${KERNEL_PKG}-headers")

  printf '%s\n' "${pkgs[@]}" | sort -u
}

# stage_edit_package_files — pick a txt file and edit it via the picker
stage_edit_package_files() {
  while true; do
    local -a choices=(); local f base n
    for f in "$PKG_DIR"/*.txt; do
      [[ -f "$f" ]] || continue
      base=$(basename "$f")
      n=$(read_pkg_file "$f" | wc -l)
      choices+=("$base" "$n package(s)")
    done
    choices+=("BACK" "Return to previous menu")

    local pick
    pick=$(dialog --title "Package files" --menu "Pick a file to edit" \
                  24 78 16 "${choices[@]}" 3>&1 1>&2 2>&3) || return
    [[ "$pick" == BACK ]] && return
    "$SCRIPT_DIR/cachyos-pkg-select.sh" "$PKG_DIR/$pick" menu
  done
}

# show_resolved_packages — preview the union before install
show_resolved_packages() {
  local preview; preview=$(collect_packages)
  local total; total=$(printf '%s\n' "$preview" | grep -c .)
  dialog --title "Resolved package set ($total total)" \
         --scrollbar --msgbox "$(printf '%s\n' "$preview" | head -400)" 24 90
}

# stage_packages — pick kernel + desktop, refresh Cuarzo if needed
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
      "Enable home_cuarzo_Arch and refresh the dynamic cz-* list now?"; then
      refresh_cuarzo_dynamic || warn "Cuarzo refresh failed"
    fi
  fi

  save_state KERNEL_PKG DESKTOP_CHOICE

  if tui_yesno "Edit packages" \
    "Open the package-file editor before finishing?"; then
    stage_edit_package_files
  fi

  show_resolved_packages
}