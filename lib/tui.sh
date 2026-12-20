#!/usr/bin/env bash
# lib/tui.sh — dialog / password-hash helpers

tui_msg()   { dialog --title "${1:-Info}" --msgbox "${2:-}" 14 80; }
tui_yesno() { dialog --title "${1:-Confirm}" --yesno "${2:-}" 14 80; }
tui_input() { dialog --title "$1" --inputbox "$2" 10 80 "${3:-}" 3>&1 1>&2 2>&3; }
tui_menu()  { local t=$1 p=$2; shift 2; dialog --title "$t" --menu "$p" 24 94 16 "$@" 3>&1 1>&2 2>&3; }

# ask_password_hash <title> <prompt>  → prints a SHA-512 crypt hash
ask_password_hash() {
  local title="$1" prompt="$2" p1 p2
  p1=$(dialog --title "$title" --passwordbox "$prompt" 10 60 3>&1 1>&2 2>&3) || return 1
  p2=$(dialog --title "$title" --passwordbox "Repeat password" 10 60 3>&1 1>&2 2>&3) || return 1
  [[ -n "$p1" && "$p1" == "$p2" ]] || { tui_msg "Password" "Passwords are empty or do not match."; return 1; }
  printf '%s' "$p1" | openssl passwd -6 -stdin
}