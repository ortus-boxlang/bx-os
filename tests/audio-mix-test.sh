#!/usr/bin/env bash
# `bxrig audio devices|default|volume|mute|apps|app|eq|advanced` with a fake pactl and systemctl. Usage: audio-mix-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin"
export LOG="$tmp/log"; : > "$LOG"
vol() { echo "{\"front-left\":{\"value\":65536,\"value_percent\":\"$1%\"}}"; }
echo '{"server_name":"PulseAudio (on PipeWire 1.0)","default_sink_name":"bluez_output.AA_BB.1","default_source_name":"alsa_input.pci.analog"}' > "$tmp/info.json"
cat > "$tmp/sinks.json" <<JSON
[{"index":5,"name":"bluez_output.AA_BB.1","description":"Sony WH-1000XM5","mute":false,"volume":$(vol 60),"properties":{"device.bus":"bluetooth"}},
 {"index":6,"name":"alsa_output.pci.analog","description":"Built-in speakers","mute":true,"volume":$(vol 30),"properties":{"device.form_factor":"internal"}},
 {"index":7,"name":"alsa_output.hdmi-stereo","description":"DELL U2723QE","mute":false,"volume":$(vol 100),"properties":{}}]
JSON
cat > "$tmp/sources.json" <<JSON
[{"index":1,"name":"alsa_output.pci.analog.monitor","description":"Monitor","mute":false,"volume":$(vol 100),"properties":{}},
 {"index":2,"name":"alsa_input.pci.analog","description":"Built-in microphone","mute":false,"volume":$(vol 70),"properties":{"device.form_factor":"microphone"}}]
JSON
cat > "$tmp/inputs.json" <<JSON
[{"index":41,"sink":5,"mute":false,"volume":$(vol 80),"properties":{"application.name":"Spotify","application.process.binary":"spotify","application.icon_name":"spotify"}}]
JSON
stub pactl 'if [[ "$1" == "--format=json" ]]; then shift; fi
case "$*" in
	info) cat "'"$tmp"'/info.json";;
	"list sinks") cat "'"$tmp"'/sinks.json";;
	"list sources") cat "'"$tmp"'/sources.json";;
	"list sink-inputs") cat "'"$tmp"'/inputs.json";;
	*) echo "pactl $*" >> "$LOG";;
esac'
stub systemctl 'echo "systemctl $*" >> "$LOG"'
run() { env HOME="$tmp/home" BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
au() { run "$binary" audio "$@"; }

au devices --json | jq -e '(.data.sinks | length) == 3 and .data.sinks[0].default == true and .data.sinks[0].kind == "bluetooth" and .data.sinks[0].volume == 60 and .data.sinks[1].muted == true and .data.sinks[1].kind == "speakers" and .data.sinks[2].kind == "hdmi" and (.data.sources | length) == 1 and .data.sources[0].name == "alsa_input.pci.analog" and .data.sources[0].kind == "microphone"' >/dev/null || fail 'devices: sinks, kinds, default, no monitors in sources'
au apps --json | jq -e '(.data.apps | length) == 1 and .data.apps[0].id == 41 and .data.apps[0].name == "Spotify" and .data.apps[0].volume == 80 and .data.apps[0].sink == "bluez_output.AA_BB.1"' >/dev/null || fail 'apps: the playing app and its output'

[[ "$(code "$binary" audio mute)" == 2 ]] || fail 'mute without --yes is a plan (2)'
[[ ! -s "$LOG" ]] || fail 'a plan runs nothing'
au default sink alsa_output.pci.analog --yes >/dev/null; grep -q 'pactl set-default-sink alsa_output.pci.analog' "$LOG" || fail 'default sink'
au default source alsa_input.pci.analog --yes >/dev/null; grep -q 'pactl set-default-source alsa_input.pci.analog' "$LOG" || fail 'default source'
[[ "$(code "$binary" audio default sink nope --yes)" == 4 ]] || fail 'an unknown device exits 4'
au volume 40 --yes >/dev/null; grep -q 'pactl set-sink-volume @DEFAULT_SINK@ 40%' "$LOG" || fail 'volume'
au volume source 55 --yes >/dev/null; grep -q 'pactl set-source-volume @DEFAULT_SOURCE@ 55%' "$LOG" || fail 'source volume'
[[ "$(code "$binary" audio volume 200 --yes)" == 2 ]] || fail 'volume above 150 exits 2'
au mute --yes >/dev/null; grep -q 'pactl set-sink-mute @DEFAULT_SINK@ toggle' "$LOG" || fail 'mute toggles by default'
au mute on --yes >/dev/null; grep -q 'pactl set-sink-mute @DEFAULT_SINK@ 1' "$LOG" || fail 'mute on'
au mute source off --yes >/dev/null; grep -q 'pactl set-source-mute @DEFAULT_SOURCE@ 0' "$LOG" || fail 'source mute off'
au app 41 volume 30 --yes >/dev/null; grep -q 'pactl set-sink-input-volume 41 30%' "$LOG" || fail 'app volume'
au app 41 mute on --yes >/dev/null; grep -q 'pactl set-sink-input-mute 41 1' "$LOG" || fail 'app mute'
au app 41 route alsa_output.hdmi-stereo --yes >/dev/null; grep -q 'pactl move-sink-input 41 alsa_output.hdmi-stereo' "$LOG" || fail 'app route'

# the equalizer
au eq status --json | jq -e '.data.on == false and .data.preset == "flat" and (.data.bands | length) == 10 and (.data.freqs | length) == 10 and (.data.presets | length) == 5' >/dev/null || fail 'eq status defaults'
[[ "$(code "$binary" audio eq preset bass)" == 2 ]] || fail 'eq preset without --yes is a plan'
[[ ! -e "$tmp/cfg/bxrig/audio.json" ]] || fail 'a plan writes nothing'
au eq preset bass --yes >/dev/null
au eq status --json | jq -e '.data.on == true and .data.preset == "bass" and .data.bands[0] == 6' >/dev/null || fail 'eq preset bass saved'
conf="$tmp/cfg/pipewire/pipewire.conf.d/bxrig-eq.conf"
grep -q 'libpipewire-module-filter-chain' "$conf" && grep -q '"Freq" = 31 "Q" = 1.0 "Gain" = 6.0' "$conf" || fail 'eq drop-in has the filter chain and the gains'
grep -q 'systemctl --user restart pipewire pipewire-pulse wireplumber' "$LOG" || fail 'applying restarts the sound server'
au eq band 3 --value=-4 --yes >/dev/null; au eq status --json | jq -e '.data.bands[2] == -4 and .data.preset == "custom"' >/dev/null || fail 'eq band'
au eq preamp --value=-3 --yes >/dev/null; grep -q '"Mult" = 0.7079' "$conf" || fail 'preamp -3 dB is a gain of 0.7079'
[[ "$(code "$binary" audio eq band 11 3 --yes)" == 2 ]] || fail 'band out of range exits 2'
[[ "$(code "$binary" audio eq band 2 20 --yes)" == 2 ]] || fail 'gain out of range exits 2'
au eq off --yes >/dev/null; [[ ! -e "$conf" ]] || fail 'eq off removes the drop-in'

# advanced
au advanced get --json | jq -e '.data.rate == 48000 and .data.latency == "balanced" and .data.echo == false and .data.boost == false' >/dev/null || fail 'advanced defaults'
au advanced set rate 96000 --yes >/dev/null; grep -q 'default.clock.rate = 96000' "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-quality.conf" || fail 'rate drop-in'
au advanced set latency low --yes >/dev/null; grep -q 'default.clock.quantum = 256' "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-quality.conf" || fail 'latency low is a 256 sample buffer'
au advanced set echo on --yes >/dev/null; grep -q 'libpipewire-module-echo-cancel' "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-echo.conf" || fail 'echo cancellation drop-in'
au advanced set balance --value=-20 --yes >/dev/null; grep -q 'pactl set-sink-volume @DEFAULT_SINK@ 100% 60%' "$LOG" || fail 'balance leans to the left'
au advanced set boost on --yes >/dev/null; au advanced get --json | jq -e '.data.boost == true and .data.balance == -20 and .data.rate == 96000' >/dev/null || fail 'advanced settings are saved'
[[ "$(code "$binary" audio advanced set rate 12345 --yes)" == 2 ]] || fail 'a bad rate exits 2'
[[ "$(code "$binary" audio advanced set nonsense on --yes)" == 2 ]] || fail 'an unknown key exits 2'
# mono is a PipeWire-Pulse sink; noise and normalize need a LADSPA plugin
au advanced set mono on --yes >/dev/null; grep -q 'module-remap-sink sink_name=bxrig_mono' "$tmp/cfg/pipewire/pipewire-pulse.conf.d/bxrig-mono.conf" || fail 'mono drop-in'
au advanced set mono off --yes >/dev/null; [[ ! -e "$tmp/cfg/pipewire/pipewire-pulse.conf.d/bxrig-mono.conf" ]] || fail 'mono off removes the drop-in'
export BXRIG_LADSPA_DIR="$tmp/ladspa"; mkdir -p "$tmp/ladspa"
[[ "$(code "$binary" audio advanced set noise on --yes)" == 4 ]] || fail 'noise without the plugin exits 4'
au advanced get --json | jq -e '.data.noise == false' >/dev/null || fail 'a refused noise setting changes nothing'
touch "$tmp/ladspa/librnnoise_ladspa.so" "$tmp/ladspa/fast_lookahead_limiter_1913.so"
au advanced set noise on --yes >/dev/null; grep -q 'noise_suppressor_mono' "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-noise.conf" || fail 'noise drop-in'
au advanced set normalize on --yes >/dev/null; grep -q 'fast_lookahead_limiter_1913' "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-loudness.conf" || fail 'loudness drop-in'
au advanced set noise off --yes >/dev/null; [[ ! -e "$tmp/cfg/pipewire/pipewire.conf.d/bxrig-noise.conf" ]] || fail 'noise off removes the drop-in'

rm "$tmp/bin/pactl"
[[ "$(code env PATH="/usr/bin:/bin" "$binary" audio devices)" == 4 ]] || fail 'no pactl exits 4'
[[ "$(code "$binary" audio bogus)" == 2 ]] || fail 'unknown subcommand exits 2'
echo "audio-mix-test: ok"
