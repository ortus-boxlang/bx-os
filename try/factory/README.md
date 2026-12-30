# Image factory

`build-image.sh` builds the Try BxOS disk: Arch Linux with BxOS installed and set up with the wizard's defaults. First boot only asks for language, keyboard, time zone and the account ([first boot](../../website/docs/try/first-boot.md)). The design is in [website/docs/try/factory.md](../../website/docs/try/factory.md).

## Run it

It runs as root in a privileged Arch container (loop devices, mounts, chroot). From a bx-os checkout with a built `dist/bxos`:

```bash
docker run --rm --privileged -v /dev:/dev -v "$PWD/out:/out" -v "$PWD:/src:ro" -v "$PWD/dist/bxos:/bxos:ro" archlinux:latest bash /src/try/factory/build-image.sh
```

The disk is `out/bxos-try-x86_64.img` (48G, sparse). Logs are next to it: `pacstrap.log`, `install.log`, `init.log` and `mkinitcpio.log`.

## Phases

Each phase works on the same disk file, so a failed one can be run again alone: `build-image.sh install skel finish`.

| Phase | What it does |
|---|---|
| base | GPT disk, 2 GiB ESP, btrfs subvolumes (`@ @home @log @pkg @snapshots`), `pacstrap` from the Arch Archive snapshot, Limine |
| install | `install.sh` stages, then `bxos init --defaults --yes` as a temporary build user, then the `bxos-full-os` package |
| skel | the build user's home becomes `/etc/skel`; its home path and name become `@BXOS_HOME@` and `@BXOS_USER@` (listed in `/usr/share/bxos/skel-paths.txt`) |
| finish | build user and proxy CA removed, `bxos-first-boot.service` enabled, caches cleared, a generic initramfs, ESP written |

Inputs are environment variables, listed at the top of `build-image.sh`. For a local test image add `-e DEBUG=1` (root has no password) and, where GitHub downloads are blocked, `-e MATCHBOX_FILE=/path` and `-e ALLOW_INIT_FAILURES=1`. Never publish an image built with any of these.

## Boot it in QEMU

```bash
qemu-system-x86_64 -machine q35 -accel kvm -cpu host -smp 4 -m 6144 -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=vars.fd -drive file=out/bxos-try-x86_64.img,format=raw,if=virtio,snapshot=on -device virtio-vga -netdev user,id=n0 -device virtio-net-pci,netdev=n0
```

`vars.fd` is a copy of `OVMF_VARS_4M.fd`. `snapshot=on` keeps the disk file clean, so every boot is a first boot. Without KVM use `-accel tcg,thread=multi -cpu max`: it works, but `useradd` alone takes about 3 minutes while it copies the template home.

## Tested

In a cloud sandbox, x86_64 under TCG: the image builds (922 packages), boots with Limine, mounts the btrfs root, runs first boot on tty1, and the account, password, language, time zone and done file are all set. That sandbox blocks some GitHub and AUR downloads, so a few apps and the login screen were missing there; a CI build has them.

Not tested yet: aarch64, the login screen after first boot, the desktop session.
