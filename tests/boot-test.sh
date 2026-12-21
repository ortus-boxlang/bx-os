#!/usr/bin/env bash
# `bxos setup boot`: the plan (package, theme, hook, default), hook and splash detection, the hook edit itself. Usage: boot-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"
for t in sudo pacman plymouth-set-default-theme; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; done
printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp/bin/pacman"   # plymouth not installed (pacman -Q fails)
stub_id
printf '#!/bin/sh\necho /dev/mapper/root\n' > "$tmp/bin/findmnt"
printf '#!/bin/sh\nif [ "$FAKE_LUKS" = 1 ]; then printf "part\\ncrypt\\ndisk\\n"; else printf "part\\ndisk\\n"; fi\n' > "$tmp/bin/lsblk"
chmod +x "$tmp/bin"/*
echo 'HOOKS=(base udev autodetect block filesystems fsck)' > "$tmp/mk.conf"
echo 'BOOT_IMAGE=/vmlinuz root=UUID=x rw' > "$tmp/cmdline"
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" BXOS_MKINITCPIO="$tmp/mk.conf" BXOS_CMDLINE="$tmp/cmdline" BXOS_PLYMOUTH_DIR="$tmp/themes" BXOS_BOOT_DIR="$tmp/boot" BXOS_ETC_DEFAULT_DIR="$tmp/noetc" "$@"; }
out="$(run "$binary" setup boot --dry-run --json)" || fail "dry run: $out"
echo "$out" | jq -e '(.data.steps | map(.id) == ["package","theme","hook","default"]) and (.data.notes | map(select(test("splash"))) | length == 1)' >/dev/null || fail "plan: $out"
# with the hook and splash already there: no hook step, no splash note
echo 'HOOKS=(base systemd plymouth autodetect)' > "$tmp/mk.conf"; echo 'root=x quiet splash' > "$tmp/cmdline"
run "$binary" setup boot --dry-run --json | jq -e '(.data.steps | map(.id) | index("hook") == null) and (.data.notes | map(select(test("splash"))) | length == 0)' >/dev/null || fail 'hook and splash detected'
run "$binary" setup boot --dry-run --json | jq -e '.data.notes | map(select(test("not encrypted"))) | length == 1' >/dev/null || fail 'plain disk: the note says the unlock screen will not appear'
FAKE_LUKS=1 run env FAKE_LUKS=1 "$binary" setup boot --dry-run --json | jq -e '.data.notes | map(select(test("BxOS unlock screen"))) | length == 1' >/dev/null || fail 'encrypted disk: the note names the unlock screen'
# the sed BxOS runs puts plymouth after systemd, else after udev, and never twice
echo 'HOOKS=(base udev autodetect block filesystems fsck)' > "$tmp/mk.conf"
sedexpr="$(run "$binary" setup boot --dry-run --json | jq -r '.data.steps[] | select(.id=="hook") | .commands[1][4]')"
for pair in 'HOOKS=(base udev autodetect)|HOOKS=(base udev plymouth autodetect)' 'HOOKS=(base systemd autodetect sd-encrypt)|HOOKS=(base systemd plymouth autodetect sd-encrypt)' 'HOOKS=(base udev plymouth)|HOOKS=(base udev plymouth)'; do
	echo "${pair%%|*}" > "$tmp/t.conf"; sed -i -E "$sedexpr" "$tmp/t.conf"
	[[ "$(cat "$tmp/t.conf")" == "${pair##*|}" ]] || fail "hook edit: ${pair%%|*} -> $(cat "$tmp/t.conf")"
done
# the kernel command line: the loader is found, `quiet splash` is added once with a backup, and undo restores the file
mkdir -p "$tmp/etcdef" "$tmp/boot"; rm -rf "$tmp/boot/loader"
run2() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" BXOS_MKINITCPIO="$tmp/mk.conf" BXOS_CMDLINE="$tmp/cmdline" BXOS_PLYMOUTH_DIR="$tmp/themes" BXOS_BOOT_DIR="$tmp/boot" BXOS_ETC_DEFAULT_DIR="$tmp/etcdef" "$@"; }
echo 'root=x rw' > "$tmp/cmdline"
printf 'ESP_PATH="/boot"\nKERNEL_CMDLINE[default]+="nowatchdog rw"\n' > "$tmp/etcdef/limine"
run2 "$binary" setup boot --dry-run --json | jq -e '(.data.steps | map(.id) | index("cmdline") != null) and (.data.notes | map(select(test("kernel command line"))) | length == 0)' >/dev/null || fail 'limine: the plan has a cmdline step'
sedexpr="$(run2 "$binary" setup boot --dry-run --json | jq -r '.data.steps[] | select(.id=="cmdline") | .commands[1][4]')"
cp "$tmp/etcdef/limine" "$tmp/l.conf"; sed -i -E "$sedexpr" "$tmp/l.conf"; grep -q 'KERNEL_CMDLINE\[default\]+="nowatchdog rw splash quiet"' "$tmp/l.conf" || fail "limine edit: $(cat "$tmp/l.conf")"
sed -i -E "$sedexpr" "$tmp/l.conf"; [[ "$(grep -o splash "$tmp/l.conf" | wc -l)" == 1 ]] || fail 'limine: splash added twice'
# a /etc/default/limine without KERNEL_CMDLINE (the BxOS image) means a hand-written limine.conf: its cmdline: lines get the words, checked with sudo
printf 'TARGET_OS_NAME="BxOS"\nESP_PATH="/boot"\n' > "$tmp/etcdef/limine"
run2 "$binary" setup boot --dry-run --json | jq -e --arg f "$tmp/boot/limine.conf" '.data.steps[] | select(.id=="cmdline") | (.commands[1][5] == $f and .commands[2] == ["sudo","grep","-q","splash",$f])' >/dev/null || fail 'limine.conf: the plan edits limine.conf'
sedexpr="$(run2 "$binary" setup boot --dry-run --json | jq -r '.data.steps[] | select(.id=="cmdline") | .commands[1][4]')"
printf 'timeout: 3\n/+BxOS\n    //Linux\n    protocol: linux\n    cmdline: root=UUID=x rw quiet console=tty1\n' > "$tmp/lc.conf"; sed -i -E "$sedexpr" "$tmp/lc.conf"; sed -i -E "$sedexpr" "$tmp/lc.conf"
grep -q '^    cmdline: root=UUID=x rw quiet console=tty1 splash$' "$tmp/lc.conf" || fail "limine.conf edit: $(cat "$tmp/lc.conf")"
rm "$tmp/etcdef/limine"; printf 'GRUB_TIMEOUT=5\nGRUB_CMDLINE_LINUX_DEFAULT="loglevel=3"\nGRUB_CMDLINE_LINUX=""\n' > "$tmp/etcdef/grub"
sedexpr="$(run2 "$binary" setup boot --dry-run --json | jq -r '.data.steps[] | select(.id=="cmdline") | .commands[1][4]')"
cp "$tmp/etcdef/grub" "$tmp/g.conf"; sed -i -E "$sedexpr" "$tmp/g.conf"; grep -q 'GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 splash quiet"' "$tmp/g.conf" && grep -q 'GRUB_CMDLINE_LINUX=""' "$tmp/g.conf" || fail "grub edit: $(cat "$tmp/g.conf")"
run2 "$binary" setup boot --dry-run --json | jq -e '.data.steps[] | select(.id=="cmdline") | (.commands | map(join(" ")) | any(test("grub-mkconfig")))' >/dev/null || fail 'grub: the plan regenerates grub.cfg'
rm "$tmp/etcdef/grub"; mkdir -p "$tmp/boot/loader/entries"; printf 'title Arch\noptions root=x rw\n' > "$tmp/boot/loader/entries/arch.conf"
sedexpr="$(run2 "$binary" setup boot --dry-run --json | jq -r '.data.steps[] | select(.id=="cmdline") | .commands[1][4]')"
cp "$tmp/boot/loader/entries/arch.conf" "$tmp/e.conf"; sed -i -E "$sedexpr" "$tmp/e.conf"; grep -q '^options root=x rw splash quiet$' "$tmp/e.conf" || fail "systemd-boot edit: $(cat "$tmp/e.conf")"
rm -rf "$tmp/boot/loader"
# an unknown loader is left alone: no step, the note says where to add it
run2 "$binary" setup boot --dry-run --json | jq -e '(.data.steps | map(.id) | index("cmdline") == null) and (.data.notes | map(select(test("splash"))) | length == 1)' >/dev/null || fail 'unknown loader: a note, no step'
# splash already there: nothing to add
echo 'root=x quiet splash' > "$tmp/cmdline"; printf 'GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"\n' > "$tmp/etcdef/grub"
run2 "$binary" setup boot --dry-run --json | jq -e '.data.steps | map(.id) | index("cmdline") == null' >/dev/null || fail 'splash already on the command line: no cmdline step'
echo "boot-test: ok"
