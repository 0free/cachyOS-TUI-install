#!/usr/bin/env bash
# lib/partitions.sh — stage 1: devices, GPT, filesystems, mounts

stage_partitions() {
  require_root
  load_state

  tui_yesno "WARNING — DESTRUCTIVE" \
    "This erases the selected disk and creates a GPT layout:

      • 1 GiB EFI System Partition (FAT32 → /boot)
      • optional swap partition
      • root partition (ext4 / btrfs / XFS / ZFS / bcachefs)
      • optional data partition (NTFS / exFAT / ext4)

    NTFS is not bootable — it is offered for data only.

    ALL DATA WILL BE LOST.  Continue?" || return 1

  # --- disk picker
  local -a menu=(); local name size model
  while read -r name size model; do
    [[ -n "${name:-}" ]] && menu+=("$name" "$size  $model")
  done < <(lsblk -dpno NAME,SIZE,MODEL | sed 's/[[:space:]]\+/ /g')
  (( ${#menu[@]} )) || die "No block devices."

  DISK=$(tui_menu "Target disk" "Select disk to erase" "${menu[@]}") || return 1
  if lsblk -nrpo MOUNTPOINT "$DISK" | grep -qE '^/($|run/archiso|boot)'; then
    die "Refusing to erase live/root disk."
  fi

  # --- fs choice
  ROOT_FS=$(tui_menu "Root filesystem" \
    "Filesystem for / (NTFS is not bootable — use it as data only)." \
      ext4     "Stable default" \
      btrfs    "CoW, compression, snapshots" \
      xfs      "High-performance" \
      zfs      "ZFS root (zfs-linux)" \
      bcachefs "bcachefs root") || return 1

  DATA_FS=$(tui_menu "Data partition" "Optional extra partition" \
      none   "None" \
      ntfs   "NTFS (Windows-compatible data)" \
      exfat  "exFAT (shared/removable)" \
      ext4   "ext4 (Linux data)") || return 1

  SWAP_SIZE=$(tui_input "Swap" "Swap size in GiB (0 = no swap)" "8") || return 1
  [[ "$SWAP_SIZE" =~ ^[0-9]+$ ]] || die "Swap size must be an integer."
  (( SWAP_SIZE <= 128 )) || die "Swap > 128 GiB refused."

  tui_yesno "Confirm erase" \
    "Disk:  $DISK
    Root:  $ROOT_FS
    Data:  $DATA_FS
    Swap:  ${SWAP_SIZE} GiB

    Wipe $DISK now?" || return 1

  # --- prep
  umount -R /mnt 2>/dev/null || true
  swapoff -a 2>/dev/null || true

  local -a fstools=(gptfdisk dosfstools e2fsprogs btrfs-progs xfsprogs exfatprogs ntfs-3g)
  [[ "$ROOT_FS" == zfs ]]      && fstools+=(zfs-linux zfs-utils)
  [[ "$ROOT_FS" == bcachefs ]] && fstools+=(bcachefs-tools)
  pacman -Sy --noconfirm --needed "${fstools[@]}" >>"$LOG" 2>&1
  modprobe zfs 2>/dev/null || true
  modprobe bcachefs 2>/dev/null || true

  # --- partition table
  wipefs -a "$DISK" >/dev/null
  sgdisk --zap-all "$DISK" >/dev/null

  sgdisk -n 1:0:+1G -t 1:ef00 -c 1:"ESP" "$DISK" >/dev/null
  local n=2
  if (( SWAP_SIZE > 0 )); then
    sgdisk -n "$n:0:+${SWAP_SIZE}G" -t "$n:8200" -c "$n:SWAP" "$DISK" >/dev/null
    ((n++))
  fi
  sgdisk -n "$n:0:0" -t "$n:8300" -c "$n:CACHYROOT" "$DISK" >/dev/null
  ((n++))
  [[ "$DATA_FS" != none ]] && sgdisk -n "$n:0:0" -t "$n:8300" -c "$n:DATA" "$DISK" >/dev/null
  partx -u "$DISK" 2>/dev/null || blockdev --rereadpt "$DISK" 2>/dev/null || true
  udevadm settle

  mapfile -t PARTS < <(lsblk -nrpo NAME "$DISK" | tail -n +2)
  (( ${#PARTS[@]} >= 2 )) || die "Partition creation failed."

  local idx=1
  ESP_PART="${PARTS[0]}"
  if (( SWAP_SIZE > 0 )); then SWAP_PART="${PARTS[idx]}"; ((idx++)); else SWAP_PART=""; fi
  ROOT_PART="${PARTS[idx]}"; ((idx++))
  [[ "$DATA_FS" != none ]] && DATA_PART="${PARTS[idx]}" || DATA_PART=""

  # --- format
  mkfs.fat -F32 -n ESP "$ESP_PART" >/dev/null
  [[ -n "$SWAP_PART" ]] && mkswap -L SWAP "$SWAP_PART" >/dev/null

  case "$ROOT_FS" in
    ext4)     mkfs.ext4 -F -L CACHYROOT "$ROOT_PART" >/dev/null ;;
    btrfs)    mkfs.btrfs -f -L CACHYROOT "$ROOT_PART" >/dev/null ;;
    xfs)      mkfs.xfs -f -L CACHYROOT "$ROOT_PART" >/dev/null ;;
    zfs)
      zpool create -f -o ashift=12 -O acltype=posixacl -O xattr=sa \
        -O compression=zstd -O mountpoint=none -O canmount=noauto \
        zroot "$ROOT_PART"
      zfs create -o mountpoint=/ -o canmount=noauto zroot/root
      ;;
    bcachefs) mkfs.bcachefs --force --label CACHYROOT "$ROOT_PART" >/dev/null ;;
    *) die "Unsupported root fs: $ROOT_FS" ;;
  esac

  if [[ -n "$DATA_PART" ]]; then
    case "$DATA_FS" in
      ntfs)  mkfs.ntfs -f -L DATA "$DATA_PART" >/dev/null ;;
      exfat) mkfs.exfat -n DATA "$DATA_PART" >/dev/null ;;
      ext4)  mkfs.ext4 -F -L DATA "$DATA_PART" >/dev/null ;;
    esac
  fi

  # --- mount
  mkdir -p /mnt
  case "$ROOT_FS" in
    zfs) mount -t zfs zroot/root /mnt ;;
    *)   mount "$ROOT_PART" /mnt ;;
  esac
  mkdir -p /mnt/boot
  mount "$ESP_PART" /mnt/boot

  # --- UUIDs + opts
  ROOT_UUID=$(blkid -s UUID -o value "$ROOT_PART" 2>/dev/null || echo "")
  ROOT_OPTS=""
  case "$ROOT_FS" in
    zfs)      ROOT_UUID="zroot/root" ;;
    bcachefs) ROOT_OPTS="rootfstype=bcachefs" ;;
  esac

  save_state DISK ROOT_FS DATA_FS SWAP_SIZE ESP_PART SWAP_PART ROOT_PART DATA_PART \
             ROOT_UUID ROOT_OPTS
  tui_msg "Partitions ready" "Formatted and mounted under /mnt."
}