#!/usr/bin/env bash
# The Mac first boot script (packaging/bxos-full-os/bxos-mac-first-boot) with stand-in commands: it grows the root, makes the keyring
# once, then is done. The package step it follows is tested by tests/mac_package_test.bxs. Usage: mac-first-boot-test.sh [binary]
# (the binary is not used)
. "$(dirname "$0")/lib/harness.sh"
# the Mac first boot: grows the root to the partition less 32 MiB, never shrinks it, makes the keyring once, then is done
fb="$root/packaging/bxos-full-os/bxos-mac-first-boot"
bash -n "$fb" || fail 'first boot syntax'
mkdir -p "$tmp/fbin"
printf '#!/bin/bash\necho "/dev/nvme0n1p5[/@]"\n' > "$tmp/fbin/findmnt"
printf '#!/bin/bash\n[[ "$2" == /dev/nvme0n1p5 ]] && echo "$PART"\n' > "$tmp/fbin/blockdev"
printf '#!/bin/bash\nif [[ "$1 $2" == "filesystem usage" ]]; then printf "Overall:\\n    Device size:\\t\\t%%s\\n" "$HAVE"; else echo "btrfs $*" >> "$LOG"; fi\n' > "$tmp/fbin/btrfs"
printf '#!/bin/bash\necho "pacman-key $*" >> "$LOG"\n' > "$tmp/fbin/pacman-key"
chmod +x "$tmp/fbin"/*
fbrun() { env PATH="$tmp/fbin:$PATH" LOG="$tmp/fb.log" BXOS_MAC_STATE="$tmp/state" BXOS_MAC_GNUPG="$tmp/gnupg" PART="$1" HAVE="$2" bash "$fb"; }
: > "$tmp/fb.log"
out=$(fbrun 107374182400 3221225472) || fail "first boot failed: $out"
grep -qx "btrfs filesystem resize 1:$(( (107374182400 - 33554432) / 4096 * 4096 )) /" "$tmp/fb.log" || fail "the root grows to the partition less 32 MiB: $(cat "$tmp/fb.log")"
grep -qx "pacman-key --gpgdir $tmp/gnupg --init" "$tmp/fb.log" && grep -qx "pacman-key --gpgdir $tmp/gnupg --populate" "$tmp/fb.log" || fail "the keyring is made: $(cat "$tmp/fb.log")"
[[ -s "$tmp/state/mac-first-boot.done" ]] || fail 'the done file is written'
: > "$tmp/fb.log"; out=$(fbrun 107374182400 3221225472)
[[ "$out" == *"already done"* && ! -s "$tmp/fb.log" ]] || fail "a second run does nothing: $out $(cat "$tmp/fb.log")"
rm -rf "$tmp/state"; mkdir -p "$tmp/gnupg"; : > "$tmp/fb.log"
out=$(fbrun 107374182400 107340627968) || fail "first boot on a grown root failed: $out"
[[ ! -s "$tmp/fb.log" && "$out" == *"already uses the partition"* ]] || fail "a grown root and a keyring are left alone: $out $(cat "$tmp/fb.log")"
rm -rf "$tmp/state"; out=$(fbrun "" 1 2>&1) && fail "first boot without sizes passes: $out"
echo 'mac first boot tests passed'
