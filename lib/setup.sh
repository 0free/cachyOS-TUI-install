#!/usr/bin/env bash
# lib/setup.sh — stage 3: hostname, timezone, locale, keymap, users

stage_setup() {
  require_root
  load_state

  HOSTNAME=$(tui_input "Hostname" "System hostname" "${HOSTNAME:-cachyos}") || return 1
  [[ "$HOSTNAME" =~ ^[A-Za-z0-9-]+$ ]] || die "Invalid hostname."

  TIMEZONE=$(tui_menu "Timezone" "Select timezone" \
      America/New_York    "Eastern" \
      America/Chicago     "Central" \
      America/Denver      "Mountain" \
      America/Los_Angeles "Pacific" \
      Europe/London       "London" \
      Europe/Berlin       "Berlin" \
      Europe/Paris        "Paris" \
      Asia/Tokyo          "Tokyo" \
      Asia/Dubai          "Dubai" \
      UTC                 "UTC") || return 1

  LOCALE=$(tui_menu "Locale" "Select locale" \
      en_US.UTF-8 "English (US)" \
      en_GB.UTF-8 "English (UK)" \
      es_ES.UTF-8 "Spanish" \
      fr_FR.UTF-8 "French" \
      de_DE.UTF-8 "German" \
      ar_SA.UTF-8 "Arabic") || return 1

  KEYMAP=$(tui_menu "Keymap" "Console keymap" \
      us   "US" \
      uk   "UK" \
      es   "Spanish" \
      fr   "French" \
      de   "German" \
      ara  "Arabic") || return 1

  USERNAME=$(tui_input "User" "Create username (non-root)" "${USERNAME:-user}") || return 1
  [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "Invalid username."

  ROOT_HASH=$(ask_password_hash "Root password" "Password for root") || return 1
  USER_HASH=$(ask_password_hash "User password" "Password for $USERNAME") || return 1

  save_state HOSTNAME TIMEZONE LOCALE KEYMAP USERNAME ROOT_HASH USER_HASH
  tui_msg "Config saved" "System configuration recorded."
}