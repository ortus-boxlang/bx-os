#!/usr/bin/env bash
# `bxrig network`: status, list, speed and the changes, with a fake nmcli. Usage: network-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin"
export LOG="$tmp/log"; : > "$LOG"
# nmcli -t is terse: fields split on colons, `\:` is a colon inside a value
stub nmcli 'args="$*"
case "$args" in
	"-t -f WIFI general") echo enabled;;
	"-t -f DEVICE,TYPE,STATE,CONNECTION device status") printf "wlan0:wifi:connected:Home-5G\neth0:ethernet:connected:Wired\nlo:loopback:unmanaged:--\n";;
	"-t -f IN-USE,SSID,SIGNAL,SECURITY,FREQ device wifi list --rescan no"|"-t -f IN-USE,SSID,SIGNAL,SECURITY,FREQ device wifi list --rescan yes") printf " :Cafe:61:WPA2:2412 MHz\n*:Home-5G:78:WPA2:5180 MHz\n :Home-5G:40:WPA2:2437 MHz\n :Open Guest:55::2462 MHz\n :Far:12:WPA3:5955 MHz\n";;
	"-t -f NAME,TYPE,AUTOCONNECT connection show") printf "Home-5G:802-11-wireless:yes\nCafe:802-11-wireless:no\nWired:802-3-ethernet:yes\n";;
	"-t -f IP4.ADDRESS,IP4.GATEWAY,IP4.DNS device show wlan0") printf "IP4.ADDRESS[1]:192.168.1.42/24\nIP4.GATEWAY:192.168.1.1\nIP4.DNS[1]:1.1.1.1\nIP4.DNS[2]:9.9.9.9\n";;
	"-t -g connection.metered connection show Home-5G") echo no;;
	"-t -g CAPABILITIES.SPEED device show eth0") echo "1000 Mb/s";;
	"-t -g CONNECTIVITY general") echo "${CONNECTIVITY:-full}";;
	"-t -f NAME,TYPE connection show --active") printf "Home-5G:802-11-wireless\nWired:802-3-ethernet\nwork:vpn\n"; [[ -z "${HOTSPOT:-}" ]] || echo "Hotspot:802-11-wireless";;
	"-t -g 802-11-wireless.ssid connection show Hotspot") echo "My;Hot";;
	"-t -s -g 802-11-wireless-security.psk connection show Hotspot") echo "pa:ss";;
	*) echo "nmcli $*" >> "$LOG";;
esac'
stub ip 'printf "10.42.0.23 lladdr AA:BB:CC:DD:EE:01 REACHABLE\n10.42.0.40 lladdr aa:bb:cc:dd:ee:02 STALE\n10.42.0.99  FAILED\n"'
stub qrencode 'echo "QR:$6"'
run() { env HOME="$tmp/home" BXRIG_STATE_HOME="$tmp/state" BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
nw() { run "$binary" network "$@"; }

nw status --json | jq -e '.data.radio == "enabled" and .data.ssid == "Home-5G" and .data.signal == 78 and .data.band == "5 GHz" and .data.security == "WPA2" and .data.ip == "192.168.1.42" and .data.gateway == "192.168.1.1" and (.data.dns | length) == 2 and .data.vpn == "work" and .data.captive == false and .data.ethernet.plugged == true and .data.ethernet.speed == "1000 Mb/s" and .data.hotspot.on == false' >/dev/null || fail 'status'
CONNECTIVITY=portal nw status --json | jq -e '.data.captive == true' >/dev/null || fail 'status: a sign-in page is a captive portal'

nw list --json | jq -e '(.data.networks | length) == 4 and .data.networks[0].ssid == "Home-5G" and .data.networks[0].active == true and .data.networks[0].signal == 78 and .data.networks[1].ssid == "Cafe" and .data.networks[1].saved == true and .data.networks[1].auto == false and .data.networks[1].band == "2.4 GHz"' >/dev/null || fail 'list: active first, strongest copy kept, saved and auto'
nw list --json | jq -e '([.data.networks[] | select(.ssid == "Open Guest")][0].security == "open") and ([.data.networks[] | select(.ssid == "Far")][0].band == "6 GHz")' >/dev/null || fail 'list: open and 6 GHz'
nw list --rescan --json >/dev/null || fail 'list --rescan'

# changes need --yes
[[ "$(code "$binary" network forget Cafe)" == 2 ]] || fail 'forget without --yes is a plan (2)'
[[ ! -s "$LOG" ]] || fail 'a plan runs nothing'
nw forget Cafe --yes --json | jq -e '.data.state == "forgotten"' >/dev/null || fail 'forget'
grep -q 'nmcli connection delete id Cafe' "$LOG" || fail 'forget runs nmcli connection delete'
nw disconnect Cafe --yes >/dev/null || fail 'disconnect'
grep -q 'nmcli connection down id Cafe' "$LOG" || fail 'disconnect runs nmcli connection down'
nw disconnect ethernet --yes >/dev/null || fail 'disconnect ethernet'
grep -q 'nmcli device disconnect eth0' "$LOG" || fail 'disconnect ethernet runs nmcli device disconnect'
echo 'secret pw' > "$tmp/pw"
nw join Cafe --password-file="$tmp/pw" --yes >/dev/null || fail 'join'
grep -q 'nmcli device wifi connect Cafe password secret pw' "$LOG" || fail 'join passes the first line of the file as the password'
nw join Hidden --hidden --yes >/dev/null
grep -q 'nmcli device wifi connect Hidden hidden yes' "$LOG" || fail 'join --hidden'
nw join Cafe --password-file="$tmp/pw" --dry-run --json | jq -e '.dry_run == true' >/dev/null || fail 'join dry run'
if nw join Cafe --password-file="$tmp/pw" --dry-run 2>&1 | grep -q 'secret'; then fail 'the password is never printed'; fi
nw auto Cafe on --yes >/dev/null; grep -q 'nmcli connection modify Cafe connection.autoconnect yes' "$LOG" || fail 'auto on'
nw metered Home-5G off --yes >/dev/null; grep -q 'nmcli connection modify Home-5G connection.metered no' "$LOG" || fail 'metered off'
[[ "$(code "$binary" network auto Cafe maybe --yes)" == 2 ]] || fail 'auto needs on or off'
nw radio off --yes >/dev/null; grep -q 'nmcli radio wifi off' "$LOG" || fail 'radio off'
nw hotspot on --ssid=MyHot --yes >/dev/null; grep -q 'nmcli device wifi hotspot ifname wlan0 ssid MyHot' "$LOG" || fail 'hotspot on'
nw hotspot off --yes >/dev/null; grep -q 'nmcli connection down Hotspot' "$LOG" || fail 'hotspot off'
nw hotspot clients --json | jq -e '(.data.clients | length) == 2 and .data.clients[0].ip == "10.42.0.23" and .data.clients[0].mac == "aa:bb:cc:dd:ee:01" and .data.clients[1].state == "stale"' >/dev/null || fail 'hotspot clients lists who is connected and skips failed entries'
[[ "$(code "$binary" network hotspot qr)" == 4 ]] || fail 'hotspot qr with the hotspot off exits 4'
HOTSPOT=1 nw hotspot qr --json | jq -e '.data.payload == "WIFI:T:WPA;S:My\\;Hot;P:pa\\:ss;;" and (.data.text | startswith("QR:"))' >/dev/null || fail "hotspot qr payload: $(HOTSPOT=1 nw hotspot qr --json)"
nw hotspot status --json | jq -e '.data.on == false' >/dev/null || fail 'hotspot status'

# speed: the last network result
nw speed --json | jq -e '.data.down == ""' >/dev/null || fail 'speed before any test'
mkdir -p "$tmp/state/bxrig"
echo '{"network":{"download":"412.67 Mbit/s","upload":"98.10 Mbit/s","ping":"12 ms","at":"2026-12-05T10:00:00"}}' > "$tmp/state/bxrig/speedtest-last.json"
nw speed --json | jq -e '.data.down == "412.67 Mbit/s" and .data.ping == "12 ms"' >/dev/null || fail 'speed after a test'

# no nmcli
rm "$tmp/bin/nmcli"
[[ "$(code env PATH="/usr/bin:/bin" "$binary" network status)" == 4 ]] || fail 'no nmcli exits 4'
[[ "$(code "$binary" network bogus)" == 2 ]] || fail 'unknown subcommand exits 2'
echo "network-test: ok"
