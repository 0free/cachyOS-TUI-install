# cachyOS-TUI-install

A **TUI (terminal user interface) installer** for a minimal GUI **CachyOS** Linux
installation on **UEFI + GPT** systems.

Everything runs from the official **CachyOS live ISO** — no separate USB, no
manual partitioning, no hand-written `pacstrap`. Just boot the live ISO, run one
command, and follow the menus.

```
Boot CachyOS live ISO (UEFI)
        │
        ▼
curl -fsSL https://raw.githubusercontent.com/0free/cachyOS-TUI-install/main/install.sh | bash
        │
        ▼
┌─────────────────────────────────────────────┐
│  CachyOS TUI Installer                      │
│                                             │
│  1  Devices, GPT, filesystems, mounts       │
│  2  Packages (kernel / desktop / extra)     │
│  3  System configuration                    │
│  4  Install (pacstrap + bootloader)         │
│  5  Refresh Cuarzo dynamic package list     │
│  6  Edit package files…                     │
│  7  Quit                                    │
└─────────────────────────────────────────────┘
```

---

## Table of contents

- [Features](#features)
- [Screenshots / TUI tour](#screenshots--tui-tour)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Repository layout](#repository-layout)
- [Installation stages](#installation-stages)
  - [Stage 1 — Devices & partitions](#stage-1--devices--partitions)
  - [Stage 2 — Packages](#stage-2--packages)
  - [Stage 3 — System configuration](#stage-3--system-configuration)
  - [Stage 4 — Install](#stage-4--install)
- [Package files](#package-files)
- [Package picker](#package-picker)
- [Supported filesystems](#supported-filesystems)
- [Desktop environments](#desktop-environments)
- [Cuarzo repository](#cuarzo-repository)
- [State & logs](#state--logs)
- [Running stages standalone](#running-stages-standalone)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Disclaimer](#disclaimer)

---

## Features

- **UEFI + GPT** only — clean, modern boot layout with a FAT32 ESP.
- **Root filesystems:** `ext4`, `btrfs`, `XFS`, `ZFS`, `bcachefs`.
- **Optional data partition:** `NTFS`, `exFAT`, `ext4`.
- **Swap partition** with configurable size (`0` to omit).
- **`dialog`-based TUI** for every decision — no CLI flags to memorise.
- **`fzf` package picker** with `pacman -Si` live preview and multi-select.
- **File-driven package lists** — plain `.txt` files you can edit by hand,
  in `nano`, or through the picker.
- **Wayland desktops:**
  - **Noctalia stack:** `umbriel` + `noctalia` + `noctalia-greeter` + `luciole`
  - **Cuarzo desktop:** `cuarzo-desktop` + all `cz-*` apps
  - **Both** at once
- **Kernel choice:** CachyOS default, BORE, EEVDF, RC, LTS, or Arch `linux`.
- **Auto-refreshed Cuarzo repo** — the `home_cuarzo_Arch` repo is enabled,
  its key is imported and signed, and every `cz-*` package is listed.
- **`systemd-boot`** bootloader configured automatically (ZFS, bcachefs,
  btrfs, and XFS root are handled with the right `mkinitcpio` hooks).
- **Resumable** — each stage saves its choices to `/tmp`, so you can quit and
  re-run without losing config.
- **No `git` required** — the bootstrap fetches a tarball over `curl`.

---

## Screenshots / TUI tour

The whole flow is `dialog` menus, `fzf` pickers, and `msgbox` confirmations.

```
┌─────────────── Target disk ───────────────┐
│ Select disk to erase                      │
│                                           │
│   /dev/nvme0n1   512G   Samsung 980       │
│   /dev/sda        64G   USB Stick         │
└───────────────────────────────────────────┘

┌─────────── Root filesystem ───────────────┐
│ Filesystem for /                          │
│                                           │
│   ext4       Stable default               │
│   btrfs      CoW, compression, snapshots  │
│   xfs        High-performance             │
│   zfs        ZFS root (zfs-linux)         │
│   bcachefs   bcachefs root                │
└───────────────────────────────────────────┘
```

```
Packages> █
  base                                |  Name            : base
  base-devel                          |  Version         : 3-2
  linux-cachyos                       |  Description     : Minimal package set…
  linux-cachyos-bore                  |  Repository      : core
  btrfs-progs                         |  ...
  → TAB multi-select · ENTER confirm · ESC cancel · ctrl-a all · ctrl-d none
```

---

## Requirements

- **CachyOS official live ISO**, booted in **UEFI** mode.
- **x86_64** CPU.
- **Root** privileges in the live environment.
- **Network access** (for the repo downloads and Cuarzo packages).
- `curl` and `tar` — present on the live ISO by default.
- A disk you are willing to **erase** (the installer wipes it).

The live ISO’s `pacman` is used to install any missing TUI dependencies
(`dialog`, `fzf`, `gnupg`, `openssl`) automatically.

---

## Quick start

1. **Download** the CachyOS live ISO and write it to a USB stick.
2. **Boot** the stick in **UEFI** mode (disable CSM / legacy boot).
3. Once at the live shell, run:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/0free/cachyOS-TUI-install/main/install.sh | bash
   ```

   Or, save and inspect it first:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/0free/cachyOS-TUI-install/main/install.sh -o install.sh
   chmod +x install.sh
   sudo ./install.sh
   ```

4. Follow the four TUI stages (partitions → packages → config → install).
5. Reboot into the new system.

That’s it. The installer:

- downloads this repo to `/tmp/cachyos-tui.XXXXXX/`
- runs `cachyos-tui-install.sh`
- deletes the temp directory when you exit

---

## Repository layout

```text
cachyOS-TUI-install/
├── install.sh                    # bootstrap — fetch repo, launch TUI
├── cachyos-tui-install.sh        # main TUI menu
├── cachyos-pkg-select.sh         # standalone fzf package picker
├── lib/
│   ├── common.sh                 # logging, state, pkg-file helpers, Cuarzo repo
│   ├── tui.sh                    # dialog/fzf wrappers, password hashing
│   ├── partitions.sh             # stage 1 — GPT, filesystems, mounts
│   ├── packages.sh               # stage 2 — kernel/desktop, package files
│   ├── setup.sh                  # stage 3 — hostname, locale, users
│   └── install.sh                # stage 4 — pacstrap, chroot, bootloader
├── packages/
│   ├── base.txt                  # required base system
│   ├── fs-ext4.txt               # fs-specific extras
│   ├── fs-btrfs.txt
│   ├── fs-xfs.txt
│   ├── fs-zfs.txt
│   ├── fs-bcachefs.txt
│   ├── data-none.txt             # data-partition extras
│   ├── data-ntfs.txt
│   ├── data-exfat.txt
│   ├── data-ext4.txt
│   ├── desktop-noctalia.txt      # Noctalia Wayland stack
│   ├── desktop-cuarzo.txt        # Cuarzo desktop
│   ├── desktop-cuarzo-dynamic.txt# auto-generated cz-* list
│   └── extra.txt                 # user extras (picker edits this)
├── README.md
└── LICENSE
```

Every `.txt` file under `packages/` is a plain package list — one package name
per line, `#` comments allowed. The installer reads the union of the relevant
files at install time.

---

## Installation stages

### Stage 1 — Devices & partitions

Wipes the selected disk and creates a GPT layout:

| Partition | Size | Type | Mount | Filesystem |
|-----------|------|------|-------|-----------|
| 1 | 1 GiB | EFI System | `/boot` | FAT32 |
| 2 | variable | Linux swap | — | swap |
| 3 | rest | Linux filesystem | `/` | selected root fs |
| 4 (opt) | rest | Linux filesystem | — | selected data fs |

You choose:

- **Target disk** (won’t erase the live/root disk).
- **Root filesystem** — `ext4`, `btrfs`, `XFS`, `ZFS`, `bcachefs`.
- **Data filesystem** — `none`, `NTFS`, `exFAT`, `ext4`.
- **Swap size** — GiB, or `0` to skip.

The stage also:

- installs the needed filesystem tools into the live environment,
- formats everything,
- mounts the ESP at `/boot` and root at `/mnt`,
- computes the root UUID and required kernel options,
- saves everything to `/tmp/cachyos-tui-install.state`.

### Stage 2 — Packages

1. Pick a **kernel**: `linux-cachyos` (default), `-bore`, `-eevdf`, `-rc`,
   `-lts`, or upstream `linux`.
2. Pick a **desktop**:
   - **Noctalia** — Umbriel compositor + Noctalia shell + Noctalia greeter + Luciole file manager
   - **Cuarzo** — Cuarzo desktop + all `cz-*` apps
   - **Both**
3. If Cuarzo is selected, the installer enables the `home_cuarzo_Arch` repo,
   imports and locally signs its signing key, and refreshes
   `packages/desktop-cuarzo-dynamic.txt` with every non-debug `cz-*` package.
4. Optionally open the **package-file editor** to add/remove packages per file.
5. Preview the resolved package set before continuing.

### Stage 3 — System configuration

A single `dialog` sequence collects:

- **Hostname**
- **Timezone** (common choices)
- **Locale**
- **Console keymap**
- **Username** (non-root, added to `wheel`, `video`, `audio`, `input`, `render`)
- **Root password** and **user password** (SHA-512 crypt, entered twice)

### Stage 4 — Install

Runs the actual installation:

1. `pacstrap -K /mnt …` with the resolved package list.
2. `genfstab -U /mnt >> /mnt/etc/fstab`.
3. Timezone, `hwclock`, `locale.gen`, `locale.conf`, `vconsole.conf`,
   `hostname`, `hosts`.
4. Root password + user creation + `%wheel` sudoers.
5. `mkinitcpio.conf` hooks adjusted for the chosen root fs:
   - `ext4` / `XFS` — `fsck`
   - `btrfs` — `btrfs filesystems fsck`
   - `ZFS` — `zfs filesystems`
   - `bcachefs` — `bcachefs filesystems`
6. `mkinitcpio -P`.
7. `bootctl --path=/boot install`, `loader.conf`, and a `cachyos.conf`
   boot entry (`root=UUID=…` or `root=zfs=zroot/root`).
8. Enables `NetworkManager`, `bluetooth`, `greetd`.
9. If Cuarzo was selected, enables the `home_cuarzo_Arch` repo inside the
   target’s `pacman.conf` too.

When it finishes, the installer tells you to:

```bash
umount -R /mnt && reboot
```

---

## Package files

The `packages/` directory is the **source of truth** for what gets installed.
Each file is a plain list:

```text
# packages/base.txt — required base system
base
base-devel
linux-firmware
cachyos-keyring
cachyos-mirrorlist
cachyos-settings
cachyos-hooks
...
```

Rules:

- **One package per line.**
- Lines starting with `#` and blank lines are ignored.
- Duplicates are removed at install time.
- The picker **preserves comments and blank lines** when editing.

The installer always resolves the union of:

| File | When included |
|------|---------------|
| `base.txt` | Always |
| `fs-<ROOT_FS>.txt` | Always (e.g. `fs-btrfs.txt`) |
| `data-<DATA_FS>.txt` | Always (`data-none.txt` if no data partition) |
| `desktop-noctalia.txt` | Desktop = `noctalia` or `both` |
| `desktop-cuarzo.txt` | Desktop = `cuarzo` or `both` |
| `desktop-cuarzo-dynamic.txt` | Desktop = `cuarzo` or `both` |
| `extra.txt` | Always |
| `$KERNEL_PKG`, `$KERNEL_PKG-headers` | Always |

You can hand-edit any of these files, or use the picker.

---

## Package picker

`cachyos-pkg-select.sh` is a standalone `fzf` editor for any package file.

```bash
./cachyos-pkg-select.sh packages/extra.txt        # interactive menu
./cachyos-pkg-select.sh packages/extra.txt add    # jump straight to add
./cachyos-pkg-select.sh packages/extra.txt remove # jump straight to remove
./cachyos-pkg-select.sh packages/extra.txt show   # print current list
```

Inside the picker:

| Key | Action |
|-----|--------|
| `Tab` | multi-select |
| `Enter` | confirm selection |
| `Esc` | cancel |
| `Ctrl-A` | select all |
| `Ctrl-D` | deselect all |
| `Ctrl-/` | toggle the `pacman -Si` preview pane |

**Add mode** queries `pacman -Slq` and hides packages already in the file.
**Remove mode** queries the file’s current contents.
**Menu mode** also lets you open the file in `nano` for manual edits.

The picker works against any file, not just `extra.txt`.

---

## Supported filesystems

| Filesystem | Root (`/`) | Data | Notes |
|-----------|:----------:|:----:|-------|
| **ext4** | ✅ | ✅ | Default, simplest |
| **btrfs** | ✅ | — | `btrfs-progs`, `btrfs` initramfs hook |
| **XFS** | ✅ | — | `xfsprogs`, `xfs` initramfs hook |
| **ZFS** | ✅ | — | `zfs-linux`, `zfs` initramfs hook, `root=zfs=zroot/root` |
| **bcachefs** | ✅ | — | `bcachefs-tools`, `bcachefs` initramfs hook |
| **NTFS** | ❌ | ✅ | Not bootable; use `ntfs-3g` |
| **exFAT** | ❌ | ✅ | Shared/removable data |

> **NTFS is deliberately excluded from the root menu.** Linux cannot boot from
> NTFS as `/`. It is offered as the optional **data** partition only.

For ZFS, the installer creates a `zroot` pool and a `zroot/root` dataset
mounted at `/`. The boot entry uses `root=zfs=zroot/root`.

For bcachefs, `rootfstype=bcachefs` is added to the kernel command line.

---

## Desktop environments

### Noctalia stack

```text
packages/desktop-noctalia.txt
```

- `umbriel` — Wayland compositor
- `noctalia` — desktop shell
- `noctalia-greeter` — login greeter (registered with `greetd`)
- `luciole` — file manager
- `xdg-desktop-portal-umbriel` — portals backend
- `greetd`, `kitty`, `noto-fonts`

### Cuarzo desktop

```text
packages/desktop-cuarzo.txt         # cuarzo-desktop, cuarzo-session, greetd, tuigreet
packages/desktop-cuarzo-dynamic.txt # auto-generated cz-* from home_cuarzo_Arch
```

The dynamic file is regenerated from the repo’s package index:

```bash
pacman -Slq home_cuarzo_Arch | grep '^cz-' | grep -v -- '-debug$'
```

You can refresh it anytime from the main menu (**option 5**) or during the
packages stage.

### Both

Selecting **Both** installs the Noctalia stack and the Cuarzo stack side by
side. `greetd` is enabled once, and both greeters’ sessions are registered.

---

## Cuarzo repository

The installer imports the `home_cuarzo_Arch` repository from openSUSE OBS:

```text
https://download.opensuse.org/repositories/home:/cuarzo/Arch/$arch
```

The signing key is fetched, its fingerprint is extracted with `gpg`, and
`pacman-key --lsign-key <fingerprint>` trusts it. The repo stanza is appended
to `/etc/pacman.conf` (once, guarded by `grep`).

The same steps are repeated inside the target’s chroot during install, so the
new system can also pull Cuarzo updates.

Equivalent manual commands:

```bash
key=$(curl -fsSL https://download.opensuse.org/repositories/home:/cuarzo/Arch/x86_64/home_cuarzo_Arch.key)
fingerprint=$(gpg --quiet --with-colons --import-options show-only --import --fingerprint <<< "$key" \
  | awk -F: '$1 == "fpr" { print $10 }')

sudo pacman-key --init
sudo pacman-key --add - <<< "$key"
sudo pacman-key --lsign-key "$fingerprint"

printf '\n[home_cuarzo_Arch]\nServer = https://download.opensuse.org/repositories/home:/cuarzo/Arch/$arch\n' \
  | sudo tee -a /etc/pacman.conf

sudo pacman -Sy cuarzo-desktop
```

---

## State & logs

| Path | Purpose |
|------|---------|
| `/tmp/cachyos-tui-install.state` | Saved answers (disk, fs, hostname, users, …). Sourced on every menu loop. |
| `/tmp/cachyos-tui-install.log` | Full install log (pacstrap, mkinitcpio, bootctl, …). |

Both are created and read by `lib/common.sh`. The state file is `chmod 600`
since it contains password hashes.

You can safely quit the installer mid-way and re-run — the main menu reloads
the state and shows your current choices in brackets:

```text
1  Devices, GPT, filesystems, mounts   [btrfs]
2  Packages (kernel / desktop / extra) [linux-cachyos/cuarzo]
3  System configuration                [cachyos]
```

---

## Running stages standalone

Every stage is a plain function (`stage_partitions`, `stage_packages`,
`stage_setup`, `stage_install`) that you can source and call directly:

```bash
cd /path/to/cachyOS-TUI-install

bash -c '
  SCRIPT_DIR=$PWD
  source lib/common.sh
  source lib/tui.sh
  source lib/partitions.sh
  source lib/packages.sh
  source lib/setup.sh
  source lib/install.sh

  stage_partitions
'
```

Or drop into the picker directly:

```bash
./cachyos-pkg-select.sh packages/extra.txt add
```

---

## Troubleshooting

### “Boot the live ISO in UEFI mode”

Your live USB was booted in legacy/CSM mode. Re-enter firmware setup, disable
CSM, enable UEFI, and boot the stick again.

### “Refusing to erase live/root disk”

The installer detected the selected disk hosts the live ISO or `/boot`. Pick
a different disk — usually the internal NVMe/SSD, not the USB stick.

### Cuarzo repo fails to refresh

The installer warns but continues. Check network access and re-run
**option 5 → Refresh Cuarzo dynamic package list**.

### `pacstrap` fails

Look at `/tmp/cachyos-tui-install.log`. Common causes:

- No network (`dhcpcd` / `iwctl` on the live ISO).
- A package from `desktop-cuarzo-dynamic.txt` was removed upstream — remove
  it in the picker and retry.
- ZFS or bcachefs kernel module not loaded in the live environment — check
  `modprobe zfs` / `modprobe bcachefs`.

You can safely re-run **Stage 4** after fixing — the partitions are already
mounted and fstab is regenerated.

### `mkinitcpio` fails on ZFS root

Make sure `zfs-linux` is installed in the target (it is, via `fs-zfs.txt`).
Check `/mnt/etc/mkinitcpio.conf` has `zfs` **before** `filesystems`.

### Wrong package list resolved

Use the picker (`cachyos-pkg-select.sh`) to inspect the relevant `packages/*.txt`
file, or check the “Resolved package set” preview shown at the end of stage 2.

---

## FAQ

**Do I need to edit the package files before running?**
No. The defaults install a minimal, bootable CachyOS with the chosen desktop.
Editing is optional.

**Can I use a different kernel?**
Yes — pick any of the CachyOS kernels or upstream `linux` in stage 2.

**Can I install without a desktop?**
Not through the TUI today; the desktop menu requires `noctalia`, `cuarzo`, or
`both`. You can comment out the desktop package lines in the `.txt` files after
the initial install, or fork the scripts.

**Does the installer support Secure Boot?**
Not out of the box. The scripts don’t sign kernels or `systemd-boot` with
`sbctl`. You can add that yourself after install.

**Can I install on a disk that already has another OS?**
The installer **wipes** the selected disk. It creates a fresh GPT layout. It
does not attempt dual-boot or reuse existing partitions.

**What about LUKS / encryption?**
Not supported by the TUI. You would need to set up LUKS before running stage 4
or fork the scripts.

**Why NTFS only for data?**
Because Linux cannot boot from NTFS as `/`. NTFS is offered so you can share
data with a Windows install on another disk.

**Does the installer clean up after itself?**
`install.sh` removes its temp directory on exit via `trap`. The `pacstrap`
target under `/mnt` is of course left in place for you to boot into.

**Is the state file safe?**
It is `chmod 600`, written to `/tmp`, and disappears on reboot. Password hashes
are SHA-512 crypt, not plaintext.

---

## Disclaimer

**This software wipes entire disks.** It is provided as-is, with no warranty.
Read the scripts before running them. Test in a virtual machine before using
on real hardware. Back up any data on the target disk.

The installer makes irreversible changes to:

- the selected disk’s partition table and contents,
- `/etc/pacman.conf` in the live environment (adds Cuarzo repo),
- `/etc/pacman.conf` in the target system (adds Cuarzo repo),
- the target’s bootloader and initramfs.

You have been warned. Enjoy a clean, minimal, CachyOS Wayland desktop. 🐧