#!/usr/bin/env bash
# `bxrig bluetooth list` and the changes (connect, disconnect, forget, pair, trust, rename, power, scan) with a fake bluetoothctl and busctl.
# Usage: bluetooth-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin"
export LOG="$tmp/log"; : > "$LOG"
stub bluetoothctl 'case "$*" in
	show) printf "Controller 00:11:22:33:44:55 (public)\n\tAlias: laptop\n\tPowered: yes\n\tDiscovering: no\n";;
	devices) printf "Device AA:BB:CC:DD:EE:01 Sony WH-1000XM5\nDevice AA:BB:CC:DD:EE:02 MX Anywhere 3\nDevice AA:BB:CC:DD:EE:03 Pixel 8\n";;
	"info AA:BB:CC:DD:EE:01") printf "Device AA:BB:CC:DD:EE:01\n\tAlias: Sony WH-1000XM5\n\tIcon: audio-headset\n\tPaired: yes\n\tTrusted: yes\n\tConnected: yes\n\tBattery Percentage: 0x55 (85)\n";;
	"info AA:BB:CC:DD:EE:02") printf "Device AA:BB:CC:DD:EE:02\n\tAlias: MX Anywhere 3\n\tIcon: input-mouse\n\tPaired: yes\n\tTrusted: no\n\tConnected: no\n";;
	"info AA:BB:CC:DD:EE:03") printf "Device AA:BB:CC:DD:EE:03\n\tAlias: Pixel 8\n\tIcon: phone\n\tPaired: no\n\tTrusted: no\n\tConnected: no\n";;
	*) echo "bluetoothctl $*" >> "$LOG";;
esac'
stub busctl 'echo "busctl $*" >> "$LOG"'
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
bt() { run "$binary" bluetooth "$@"; }

bt list --json | jq -e '.data.powered == true and .data.scanning == false and (.data.devices | length) == 3 and .data.devices[0].name == "Sony WH-1000XM5" and .data.devices[0].connected == true and .data.devices[0].kind == "headphones" and .data.devices[0].battery == 85 and .data.devices[0].trusted == true' >/dev/null || fail 'list: connected first, kind, trust, battery'
bt list --json | jq -e '([.data.devices[] | select(.name == "MX Anywhere 3")][0] | .kind == "mouse" and .battery == -1 and .trusted == false) and ([.data.devices[] | select(.name == "Pixel 8")][0] | .paired == false and .kind == "phone")' >/dev/null || fail 'list: mouse without battery, unpaired phone'

[[ "$(code "$binary" bluetooth connect AA:BB:CC:DD:EE:02)" == 2 ]] || fail 'connect without --yes is a plan (2)'
[[ ! -s "$LOG" ]] || fail 'a plan runs nothing'
bt connect AA:BB:CC:DD:EE:02 --yes >/dev/null; grep -q 'bluetoothctl connect AA:BB:CC:DD:EE:02' "$LOG" || fail 'connect'
bt disconnect AA:BB:CC:DD:EE:01 --yes >/dev/null; grep -q 'bluetoothctl disconnect AA:BB:CC:DD:EE:01' "$LOG" || fail 'disconnect'
bt forget AA:BB:CC:DD:EE:02 --yes >/dev/null; grep -q 'bluetoothctl remove AA:BB:CC:DD:EE:02' "$LOG" || fail 'forget removes the device'
bt pair AA:BB:CC:DD:EE:03 --yes >/dev/null; grep -q 'bluetoothctl pair AA:BB:CC:DD:EE:03' "$LOG" || fail 'pair'
bt trust AA:BB:CC:DD:EE:03 --yes >/dev/null; grep -q 'bluetoothctl trust AA:BB:CC:DD:EE:03' "$LOG" || fail 'trust'
bt untrust AA:BB:CC:DD:EE:03 --yes >/dev/null; grep -q 'bluetoothctl untrust AA:BB:CC:DD:EE:03' "$LOG" || fail 'untrust'
bt rename AA:BB:CC:DD:EE:01 Headphones --yes >/dev/null; grep -q 'busctl set-property org.bluez /org/bluez/hci0/dev_AA_BB_CC_DD_EE_01 org.bluez.Device1 Alias s Headphones' "$LOG" || fail 'rename sets the device alias'
[[ "$(code "$binary" bluetooth rename AA:BB:CC:DD:EE:01 --yes)" == 2 ]] || fail 'rename needs a name'
bt power off --yes >/dev/null; grep -q 'bluetoothctl power off' "$LOG" || fail 'power off'
bt scan on --yes >/dev/null; grep -q 'bluetoothctl scan on' "$LOG" || fail 'scan on'
[[ "$(code "$binary" bluetooth power maybe --yes)" == 2 ]] || fail 'power needs on or off'
bt connect AA:BB:CC:DD:EE:02 --dry-run --json | jq -e '.dry_run == true' >/dev/null || fail 'dry run'
[[ "$(code "$binary" bluetooth bogus)" == 2 ]] || fail 'unknown subcommand exits 2'
rm "$tmp/bin/bluetoothctl"
[[ "$(code env PATH="/usr/bin:/bin" "$binary" bluetooth list)" == 4 ]] || fail 'no bluetoothctl exits 4'
echo "bluetooth-test: ok"
