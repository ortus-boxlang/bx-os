#!/usr/bin/env bash
# `bxos cast list|present|play|stop|receive` with fake avahi-browse, catt, atvremote, gnome-network-displays and a fake BxOS for `airplay`.
# Usage: cast-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/gc.txt" <<'T'
+;eth0;IPv4;Chromecast-abc;_googlecast._tcp;local
=;eth0;IPv4;Chromecast-abc;_googlecast._tcp;local;abc.local;192.168.1.50;8009;"id=abc" "md=Chromecast Ultra" "fn=Living room TV" "ca=4101"
=;eth0;IPv6;Chromecast-abc;_googlecast._tcp;local;abc.local;fe80::1;8009;"id=abc" "fn=Living room TV"
=;eth0;IPv4;Chromecast-def;_googlecast._tcp;local;def.local;192.168.1.51;8009;"id=def" "md=Google Home Mini" "fn=Kitchen"
T
cat > "$tmp/ap.txt" <<'T'
=;eth0;IPv4;Den\032Apple\032TV;_airplay._tcp;local;Den.local;192.168.1.60;7000;"model=AppleTV6,2" "deviceid=AA:BB"
T
stub avahi-browse 'echo "avahi-browse $*" >> "$LOG"
case "$*" in *_googlecast*) cat "$GC" ;; *_airplay*) cat "$AP" ;; esac'
stub catt 'echo "catt $*" >> "$LOG"'
# the AirPlay receiver state is read by the Airplay model from systemd (`systemctl --user is-active`), not through a second bxos
stub systemctl 'case "$*" in *is-active*) if [ "$(cat "$AIRPLAY" 2>/dev/null)" = true ]; then echo active; else echo inactive; fi ;; esac'
stub atvremote 'echo "atvremote $*" >> "$LOG"'
stub gnome-network-displays 'echo "gnd $*" >> "$LOG"'
cat > "$tmp/self" <<'FAKE'
#!/usr/bin/env bash
echo "bxos $*" >> "$LOG"
case "$1 $2" in
	"airplay status") printf '{"command":"airplay","data":{"active":%s},"ok":true,"exit":0,"schema":1}\n' "$(cat "$AIRPLAY" 2>/dev/null || echo false)" ;;
	"airplay on") echo true > "$AIRPLAY"; echo '{"ok":true}' ;;
	"airplay off") echo false > "$AIRPLAY"; echo '{"ok":true}' ;;
esac
FAKE
chmod +x "$tmp/self"
run() { env TMP_PICK="${TMP_PICK:-}" HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_SELF="$tmp/self" PATH="$tmp/bin:$PATH" LOG="$LOG" GC="$tmp/gc.txt" AP="$tmp/ap.txt" AIRPLAY="$tmp/airplay" "$@"; }
J() { run "$binary" "$@" --json; }

# list: names from the TXT friendly name or the escaped service name, IPv4 only, one per name
J cast list | jq -e '(.data.devices | map(.name)) == ["Living room TV","Kitchen","Den Apple TV"]' >/dev/null || fail "devices: $(J cast list | jq -c '.data.devices | map(.name)')"
J cast list | jq -e '(.data.devices[0] | .kind == "chromecast" and .model == "Chromecast Ultra" and .address == "192.168.1.50") and (.data.devices[2] | .kind == "airplay" and .model == "AppleTV6,2")' >/dev/null || fail 'kind, model and address'
J cast list | jq -e '.data.receive.airplay == "off" and .data.receive.googlecast == "not available" and .data.tools.present.tool == "gnome-network-displays" and .data.tools.chromecast.installed == true' >/dev/null || fail 'receive state and tools'
run "$binary" cast | grep -q 'Living room TV' || fail 'the text list shows the TVs'
# without avahi-browse nothing is found, and it says why
env HOME="$tmp/home" BXOS_SELF="$tmp/self" PATH="$tmp/nobin:/usr/bin:/bin" "$binary" cast list | grep -q 'avahi-browse is not installed' || fail 'no avahi says so'

# present opens GNOME Network Displays
: > "$LOG"; J cast present | jq -e '.ok == true' >/dev/null || fail 'present'
for i in 1 2 3 4 5 6 7 8; do grep -q '^gnd' "$LOG" && break; sleep 0.3; done; grep -q '^gnd' "$LOG" || fail "present started the app: $(cat "$LOG")"
: > "$LOG"; J cast present --dry-run | jq -e '.dry_run == true' >/dev/null && sleep 0.5 && ! grep -q '^gnd' "$LOG" || fail 'present --dry-run starts nothing'
mv "$tmp/bin/gnome-network-displays" "$tmp/gnd.off"; [[ "$(code "$binary" cast present)" == 4 ]] || fail 'present without the app is exit 4'; mv "$tmp/gnd.off" "$tmp/bin/gnome-network-displays"

# play and stop: the program of the kind of device, the name as one argument
echo x > "$tmp/talk.mp4"
: > "$LOG"; J cast play "$tmp/talk.mp4" --to="Living room TV" | jq -e '.ok == true and .data.device == "Living room TV"' >/dev/null || fail 'play on a Chromecast'
grep -qxF "catt -d Living room TV cast $tmp/talk.mp4" "$LOG" || fail "catt gets the name and the file: $(cat "$LOG")"
: > "$LOG"; J cast play https://example.com/slides --to=kitchen >/dev/null; grep -qxF 'catt -d Kitchen cast https://example.com/slides' "$LOG" || fail "a web address on a Chromecast, the name matched in any case: $(cat "$LOG")"
: > "$LOG"; J cast play "$tmp/talk.mp4" --to="Den Apple TV" >/dev/null; grep -qxF "atvremote --name Den Apple TV stream_file=$tmp/talk.mp4" "$LOG" || fail "an Apple TV gets pyatv stream_file: $(cat "$LOG")"
: > "$LOG"; J cast play https://example.com/a.mp4 --to="Den Apple TV" >/dev/null; grep -qxF 'atvremote --name Den Apple TV play_url=https://example.com/a.mp4' "$LOG" || fail 'an Apple TV gets play_url for an address'
: > "$LOG"; J cast stop --to=Kitchen >/dev/null; grep -qxF 'catt -d Kitchen stop' "$LOG" || fail 'stop'
: > "$LOG"; J cast play "$tmp/talk.mp4" --to=Kitchen --dry-run | jq -e '.dry_run == true' >/dev/null && ! grep -q '^catt' "$LOG" || fail 'play --dry-run runs nothing'
[[ "$(code "$binary" cast play "$tmp/talk.mp4")" == 2 && "$(code "$binary" cast play "$tmp/none.mp4" --to=Kitchen)" == 2 && "$(code "$binary" cast stop)" == 2 ]] || fail 'no --to, a missing file: exit 2'
[[ "$(code "$binary" cast play "$tmp/talk.mp4" --to=Nowhere)" == 4 ]] || fail 'a TV that is not found is exit 4'
mv "$tmp/bin/catt" "$tmp/catt.off"; [[ "$(code "$binary" cast play "$tmp/talk.mp4" --to=Kitchen)" == 4 ]] || fail 'catt missing is exit 4'; mv "$tmp/catt.off" "$tmp/bin/catt"

# no file given: the system file chooser
stub zenity 'echo "$TMP_PICK"'
: > "$LOG"; TMP_PICK="$tmp/talk.mp4" J cast play --to=Kitchen | jq -e '.ok == true' >/dev/null && grep -qxF "catt -d Kitchen cast $tmp/talk.mp4" "$LOG" || fail "play with no file asks with the chooser: $(cat "$LOG")"
: > "$LOG"; TMP_PICK="" J cast play --to=Kitchen | jq -e '.data.played == false' >/dev/null && ! grep -q '^catt' "$LOG" || fail 'a cancelled chooser plays nothing'

# receive: AirPlay through bxos airplay
J cast receive on | jq -e '.data.airplay == "on"' >/dev/null && grep -q '^bxos airplay on' "$LOG" || fail 'receive on'
J cast list | jq -e '.data.receive.airplay == "on"' >/dev/null || fail 'list shows AirPlay on'
J cast receive off | jq -e '.data.airplay == "off"' >/dev/null || fail 'receive off'
[[ "$(code "$binary" cast receive maybe)" == 2 && "$(code "$binary" cast frobnicate)" == 2 ]] || fail 'bad usage is exit 2'
echo "cast-test ok"
