#!/usr/bin/env bash
# lib/install.sh — stage 4: pacstrap, chroot config, bootloader

stage_install() {
  require_root
  require_uefi
  require_live
  load_state

  [[ -n "${ROOT_FS:-}" && -n "${ROOT_PART:-}" ]] || die "Run partitions stage first."
  mountpoint -q /mnt || die "/mnt is not mounted — re-run partitions stage."

  # --- package list
  info "Collecting packages…"
  mapfile -t PACKAGES < <(collect_packages)
  (( ${#PACKAGES[@]} )) || die "Package set is empty."

  local total=${#PACKAGES[@]}
  dialog --title "Installing" --infobox "Installing $total packages with pacstrap…" 8 78

  pacstrap -K /mnt "${PACKAGES[@]}" >>"$LOG" 2>&1 \
    || die "pacstrap failed — see $LOG"

  genfstab -U /mnt >> /mnt/etc/fstab

  # --- basic system
  arch-chroot /mnt ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
  arch-chroot /mnt hwclock --systohc

  sed -i -E "s/^#?${LOCALE}/${LOCALE}/" /mnt/etc/locale.gen
  arch-chroot /mnt locale-gen
  echo "LANG=$LOCALE" > /mnt/etc/locale.conf

  echo "KEYMAP=$KEYMAP" > /mnt/etc/vconsole.conf
  echo "$HOSTNAME" > /mnt/etc/hostname

  cat > /mnt/etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
EOF

  # --- users
  echo "root:$ROOT_HASH" | arch-chroot /mnt chpasswd -e
  arch-chroot /mnt useradd -m -G wheel,video,audio,input,render -s /bin/bash "$USERNAME"
  echo "$USERNAME:$USER_HASH" | arch-chroot /mnt chpasswd -e
  arch-chroot /mnt sed -i 's/^# %wheel/%wheel/' /etc/sudoers

  # --- initramfs
  local hooks="base udev autodetect microcode modconf kms keyboard keymap consolefont block"
  case "$ROOT_FS" in
    zfs)      hooks+=" zfs filesystems" ;;
    bcachefs) hooks+=" bcachefs filesystems" ;;
    btrfs)    hooks+=" btrfs filesystems" ;;
    xfs)      hooks+=" xfs filesystems" ;;
  esac
  hooks+=" fsck"
  sed -i "s|^HOOKS=.*|HOOKS=($hooks)|" /mnt/etc/mkinitcpio.conf
  arch-chroot /mnt mkinitcpio -P >>"$LOG" 2>&1

  # --- systemd-boot
  arch-chroot /mnt bootctl --path=/boot install >>"$LOG" 2>&1

  cat > /mnt/boot/loader/loader.conf <<EOF
default cachyos.conf
timeout 3
editor  no
EOF

  local rootarg
  if [[ "$ROOT_FS" == zfs ]]; then
    rootarg="root=zfs=zroot/root"
  else
    rootarg="root=UUID=$ROOT_UUID"
  fi

  cat > /mnt/boot/loader/entries/cachyos.conf <<EOF
title   CachyOS
linux   /vmlinuz-$KERNEL_PKG
initrd  /initramfs-$KERNEL_PKG.img
options $rootarg ${ROOT_OPTS} rw quiet
EOF

  # --- services
  arch-chroot /mnt systemctl enable NetworkManager bluetooth greetd 2>/dev/null || true

  # --- Cuarzo repo inside the target if needed
  if [[ "$DESKTOP_CHOICE" == cuarzo || "$DESKTOP_CHOICE" == both ]]; then
    info "Enabling Cuarzo repo in target…"
    arch-chroot /mnt bash -c '
      curl -fsSL https://download.opensuse.org/repositories/home:/cuarzo/Arch/x86_64/home_cuarzo_Arch.key -o /tmp/cuarzo.key
      fp=$(gpg --quiet --with-colons --import-options show-only --import --fingerprint /tmp/cuarzo.key 2>/dev/null | awk -F: "\$1==\"fpr\"{print \$10; exit}")
      pacman-key --init
      pacman-key --add /tmp/cuarzo.key
      pacman-key --lsign-key "$fp"
      rm -f /tmp/cuarzo.key
      grep -q "^\[home_cuarzo_Arch\]" /etc/pacman.conf || \
        printf "\n[home_cuarzo_Arch]\nServer = https://download.opensuse.org/repositories/home:/cuarzo/Arch/\$arch\n" >> /etc/pacman.conf
      pacman -Sy --noconfirm
    ' >>"$LOG" 2>&1 || warn "Cuarzo repo enable inside chroot failed"
  fi

  tui_msg "Install complete" \
    "System installed. You can unmount and reboot:

      umount -R /mnt && reboot"
}