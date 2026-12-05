# Building the image

The root filesystem is built in an **arm64 chroot on an x86_64 Linux PC** through qemu-user. Most packages come
prebuilt from the official Gentoo arm64 binhost; the rest (Qt/KDE with accessibility, kwin-x11, ffmpeg with nvv4l2,
Moonlight, Prism Launcher…) is compiled. On a 16-core PC with distcc a full first build takes a few hours,
later rebuilds minutes to an hour.

## 1. qemu-user and binfmt

- Gentoo host: `app-emulation/qemu` with `USE="static-user"` and `QEMU_USER_TARGETS="aarch64"`, then
  `rc-update add qemu-binfmt default && rc-service qemu-binfmt start`.
- Other distributions: the `qemu-user-static` (+ `binfmt-support`/`systemd-binfmt`) package.
- Check: `cat /proc/sys/fs/binfmt_misc/qemu-aarch64` shows `enabled`. If the registration has no `F` flag, copy the
  static `qemu-aarch64` binary into the chroot as `/usr/bin/qemu-aarch64`.

## 2. Chroot

Run from the repository root:

```sh
cp config.example.sh config.sh && $EDITOR config.sh     # BUILD_ROOT, user, timezone, Wi-Fi country …
. ./config.sh                                            # the commands below need BUILD_ROOT
sudo mkdir -p "${BUILD_ROOT:?}"
# Gentoo arm64 stage3, OpenRC flavour: https://www.gentoo.org/downloads/#arm64
sudo tar xpf stage3-arm64-openrc-*.tar.xz --xattrs-include='*.*' --numeric-owner -C "${BUILD_ROOT:?}"
sudo cp -a portage/. "${BUILD_ROOT:?}/etc/portage/"      # make.conf, repos.conf, masks, sets, patches
sudo scripts/switch-chroot.sh run "emerge-webrsync"
sudo scripts/switch-chroot.sh run "eselect profile set default/linux/arm64/23.0/desktop/plasma"
sudo scripts/switch-chroot.sh run "getuto && emerge -1 dev-vcs/git && emaint sync -r switch && emaint sync -r guru"
```

On a **Gentoo** build host you can set `SHARE_HOST_REPOS="yes"`: `switch-chroot.sh` then bind-mounts the host's
`/var/db/repos/gentoo`, `guru` (read-only) and `/var/cache/distfiles` — skip `emerge-webrsync` and `emaint sync -r guru`
in that case (the host keeps them up to date; add the guru repository on the host first).

Run `sudo scripts/switch-chroot.sh umount` before deleting `BUILD_ROOT`: `/dev`, `/sys` and `/run` are bind-mounted
inside it.

Repositories used (see `portage/repos.conf/`):

- `gentoo` — main tree;
- `switch` — [bell07 overlay](https://gitlab.com/bell07/gentoo-switch_overlay) (xorg-server 1.20, joycond, switch-l4t-configs, systemd-utils 255 …);
- `switch-local` — this repo's `overlay/` (switchroot BSP, NVIDIA L4T userspace, box64), synced by `build-image.sh`;
- `guru` — MangoHud and a few others.

## 3. Optional: distcc with a cross compiler (much faster)

Compilation under qemu is ~10× slower than native. With a cross compiler on the host, distcc does the compiling at full
speed while qemu only runs configure/link/install:

```sh
# on the host
emerge sys-devel/crossdev && crossdev --target aarch64-unknown-linux-gnu --gcc <same version as in the chroot>
rc-service distccd start      # listen on 127.0.0.1, --allow 127.0.0.1
# in the chroot: emerge --nodeps sys-devel/distcc, add "distcc" to FEATURES in make.conf, distcc-config --set-hosts 127.0.0.1
```

## 4. Build

```sh
sudo scripts/build-image.sh
```

Syncs `overlay/` and `rootfs/files/`, runs `emerge -uDN @world @switch` (through `scripts/emerge-cmake.sh`, see
below), configures the root with `rootfs/rootfs-config.sh` and your `config.sh`, and packs
`$BUILD_OUT/switch-gentoo-root.tar.zst` (~2.2 GB) with a device `make.conf` (no distcc, `-j4`). Copy it and its
`.sha256` to the path in `IMAGE`.

## Pitfalls under qemu-user

- **CMake does not find installed packages** (`Could NOT find Qt6UiPlugin`, `Qt6TestPrivate_DIR-NOTFOUND`) although the
  files are there: under qemu-user CMake's `find_package` sometimes fails to enumerate `/usr/lib64/cmake/<Pkg>/`.
  `scripts/emerge-cmake.sh` passes explicit `-D<Pkg>_DIR=` for every CMake package via `MYCMAKEARGS`.
- **Do not merge in parallel** while Qt/KDE packages configure (`--jobs=1`, no second emerge in the same chroot).
- **Portage sandbox** breaks CMake package lookup under qemu: `FEATURES="-sandbox -usersandbox"` (set by `emerge-cmake.sh`).
- `dev-lang/go` ↔ `go-bootstrap` cycle on a fresh chroot: emerge `dev-lang/go-bootstrap` first.
- Packages from the binhost are cached in `/var/cache/binhost/gentoo`, own builds in `/var/cache/binpkgs`.
- The nvv4l2 patch directory is pinned to `portage/patches/media-video/ffmpeg-compat-6.1.6-r1/`. When the tree bumps
  `ffmpeg-compat:6`, the build stops at `--enable-nvv4l2` (unknown option): rename the directory to the new version.

## Installing single packages on a running Switch

The image has no ebuild tree. To add a package without a full image update, build it in the chroot and unpack the
binary package on the Switch **one package at a time**, keeping merged-usr symlinks:
`scripts/safe-extract.sh` (reads one `image.tar.zst` from stdin, verifies `/usr` permissions and symlinks afterwards).
Unpacking several binpkgs in one tar stream once left `/usr` and `/usr/bin` with mode 700 — nothing could start.
