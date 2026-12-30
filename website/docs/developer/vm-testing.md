# Testing the boot and login screens in a VM

The Plymouth splash and the greetd login screen cannot be checked by the shell tests: they need a framebuffer, a GPU-less display and a real boot. Use a VM for the visual checks; the CLI tests cover the config BxOS writes.

## On a developer machine that has KVM

Check once:

```bash
ls -l /dev/kvm                       # a kvm device node
command -v qemu-system-x86_64        # QEMU with the x86_64 system emulator
cat /sys/module/kvm_intel/parameters/nested   # Y on a nested VM host
```

Download a current CachyOS desktop ISO (the same base BxOS targets) and boot it without installing anything:

```bash
iso=~/ISO/cachyos-desktop-linux-261122.iso
qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 \
  -drive file="$iso",media=cdrom,readonly=on \
  -vga virtio -display gtk,gl=on \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0
```

Boot the live environment and, from its terminal, run the BxOS installer against the live system (`bootstrap/install.sh` stages) or install CachyOS first and then BxOS on top. What to look for:

1. Reboot: the BxOS Plymouth splash appears (on an encrypted disk, the disk-unlock scene first).
2. greetd starts Noctalia Greeter: a user picker is shown, not a single hard-coded user.
3. The power menu offers Suspend, Restart and Shut down; each acts.
4. The BxOS session starts Hyprland + Noctalia; `Noctalia Greeter` used the BxOS wallpaper/palette after `bxos theme set`.
5. Lock the session: the Noctalia lock screen shows the BxOS wallpaper/tint, and the fingerprint setting still works.

QEMU with `-display gtk` shows the greeter; for screenshots use QEMU's `screendump` in the monitor or a VNC display plus `grim`/a VNC client. A serial console (`-nographic`) is useful for installer logs but will not show the greeter.

## In CI

A QEMU job needs a bootable ISO artifact. The current CI publishes the `bxos` binary but does not build an ISO, so a CI QEMU smoke test cannot run yet. Once an ISO build job exists, add a job that:

1. downloads the ISO artifact,
2. boots it with `-enable-kvm` when `/dev/kvm` is available (GitHub runners usually lack it; fall back to TCG `-accel tcg` with a longer timeout),
3. waits for the greeter framebuffer (or a serial marker set by the greeter service),
4. captures a screenshot and fails on a boot timeout.

Without an ISO, CI keeps checking the parts it can: `tests/login-test.sh` (greetd config, power/session wiring, autologin, undo), `tests/lock_screen_test.bxs` (the look keys), `tests/theme-test.sh` (live IPC calls) and `tests/noctalia_config_test.bxs` (starter config).

## Known gaps

- No real Plymouth boot, greetd greeter render or Noctalia lock-screen render has been verified yet; `COMMAND-CONTRACT.md` records this.
- `scripts/preview-login-theme.py` renders the **legacy SDDM** theme offline (it needs PySide6); it says nothing about the greetd login screen.
- A memory-only VM without a GPU still exercises the splash with `simplefb`/virtio; a real GPU can behave differently.
