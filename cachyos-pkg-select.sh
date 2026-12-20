#!/usr/bin/env bash
# cachyos-pkg-select.sh — edit a package list txt file via fzf
# Usage: cachyos-pkg-select.sh [file] [add|remove|menu]

set -Eeuo pipefail
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_root
ensure_tui

TARGET="${1:-$PKG_DIR/extra.txt}"
MODE="${2:-menu}"

[[ -f "$TARGET" ]] || { touch "$TARGET"; chmod 644 "$TARGET"; }

fzf_preview='pacman -Si {1} 2>/dev/null | sed -n "1,40p"'
fzf_common=( --height=95% --layout=reverse --border
             --preview "$fzf_preview"
             --preview-window 'right:60%:wrap'
             --bind 'ctrl-/:toggle-preview' )

do_add() {
  pacman -Sy --noconfirm >/dev/null 2>&1 || true

  local -a current=()
  while IFS= read -r p; do current+=("$p"); done < <(read_pkg_file "$TARGET")
  local -A in_cur=()
  for p in "${current[@]}"; do in_cur["$p"]=1; done

  local -a all=()
  while IFS= read -r p; do all+=("$p"); done < <(pacman -Slq | sort -u)

  local -a avail=()
  for p in "${all[@]}"; do [[ -v in_cur["$p"] ]] || avail+=("$p"); done
  (( ${#avail[@]} )) || { tui_msg "Add" "Everything from the repos is already in $(basename "$TARGET")."; return; }

  local -a picked=()
  while IFS= read -r p; do picked+=("$p"); done < <(
    printf '%s\n' "${avail[@]}" | fzf --multi \
      --prompt='ADD to '"$(basename "$TARGET")"'> ' \
      --header='TAB multi-select • ENTER add • ESC cancel • ctrl-a all • ctrl-d none' \
      --bind 'ctrl-a:select-all' --bind 'ctrl-d:deselect-all' \
      "${fzf_common[@]}" || true
  )
  (( ${#picked[@]} )) || return

  pkg_file_add "$TARGET" "${picked[@]}"
  tui_msg "Add" "Added ${#picked[@]} package(s) to $(basename "$TARGET")."
}

do_remove() {
  local -a current=()
  while IFS= read -r p; do current+=("$p"); done < <(read_pkg_file "$TARGET")
  (( ${#current[@]} )) || { tui_msg "Remove" "Nothing to remove from $(basename "$TARGET")."; return; }

  local -a picked=()
  while IFS= read -r p; do picked+=("$p"); done < <(
    printf '%s\n' "${current[@]}" | fzf --multi \
      --prompt='REMOVE from '"$(basename "$TARGET")"'> ' \
      --header='TAB multi-select • ENTER remove • ESC cancel • ctrl-a all • ctrl-d none' \
      --bind 'ctrl-a:select-all' --bind 'ctrl-d:deselect-all' \
      "${fzf_common[@]}" || true
  )
  (( ${#picked[@]} )) || return

  pkg_file_remove "$TARGET" "${picked[@]}"
  tui_msg "Remove" "Removed ${#picked[@]} package(s) from $(basename "$TARGET")."
}

do_show() {
  local n; n=$(read_pkg_file "$TARGET" | wc -l)
  local shown; shown=$(read_pkg_file "$TARGET" | head -500)
  dialog --title "Current contents: $(basename "$TARGET")  ($n packages)" \
         --scrollbar --msgbox "$shown" 24 90
}

file_menu() {
  while true; do
    local n; n=$(read_pkg_file "$TARGET" | wc -l)
    local choice
    choice=$(dialog --title "Edit: $(basename "$TARGET")  ($n packages)" \
                    --menu "Choose an action" 20 78 10 \
        1 "Add packages…" \
        2 "Remove packages…" \
        3 "Show current list" \
        4 "Open in nano (manual edit)" \
        5 "Done" 3>&1 1>&2 2>&3) || return
    case "$choice" in
      1) do_add ;;
      2) do_remove ;;
      3) do_show ;;
      4) command -v nano >/dev/null && nano "$TARGET" || vi "$TARGET" ;;
      5) return ;;
    esac
  done
}

case "$MODE" in
  add)    do_add ;;
  remove) do_remove ;;
  show)   do_show ;;
  menu|*) file_menu ;;
esac