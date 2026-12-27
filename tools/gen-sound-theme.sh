#!/usr/bin/env bash
# Builds the BxOS sound theme (assets/sounds/bxos) from two CC-BY-SA-4.0 themes: KDE's Ocean and Ubuntu's Yaru.
# Short, frequent sounds (volume, bell, devices, power, dialogs, messages) come from Yaru so they never get tiring; the bigger moments
# (login, logout, success, battery, alarms, calls) come from Ocean. Every sound is converted to 48 kHz stereo Ogg Vorbis, trimmed of
# leading silence and brought to the same peak level, so the set sounds like one theme.
#
# Usage: tools/gen-sound-theme.sh OCEAN_STEREO_DIR YARU_STEREO_DIR
#   OCEAN_STEREO_DIR  usr/share/sounds/ocean/stereo from the ocean-sound-theme package (Arch extra)
#   YARU_STEREO_DIR   usr/share/sounds/Yaru/stereo from the yaru-theme-sound package (Debian/Ubuntu)
# Also writes assets/sounds/startup.wav, the theme's desktop-login as a WAV: the boot service plays it with aplay, which reads WAV only.
# Needs sox with Ogg Vorbis support.
set -euo pipefail

ocean="${1:?the Ocean stereo folder}"
yaru="${2:?the Yaru stereo folder}"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/assets/sounds/bxos"

# The events taken from Yaru (short and light). Everything else Ocean has comes from Ocean.
yaruEvents=(audio-volume-change bell device-added device-removed dialog-error dialog-question dialog-warning
	message-new-email message-new-instant message power-plug power-unplug complete)
# Ocean sounds left out: the theme demo reel.
skipOcean=(theme-demo)

# Converts one sound into the theme: 48 kHz stereo, no leading silence, peak at -3 dB.
convert() {
	sox -t ogg "$1" -t ogg -r 48000 -c 2 -C 5 "$out/stereo/$2.oga" silence 1 0.002 -60d norm -3
}

rm -rf "$out"
mkdir -p "$out/stereo"
declare -A taken=()
for event in "${yaruEvents[@]}"; do
	convert "$yaru/$event.oga" "$event"
	taken[$event]=yaru
done
for file in "$ocean"/*.oga; do
	event="$(basename "$file" .oga)"
	[[ -n "${taken[$event]:-}" || " ${skipOcean[*]} " == *" $event "* ]] && continue
	convert "$file" "$event"
	taken[$event]=ocean
done

cat > "$out/index.theme" <<'THEME'
[Sound Theme]
Name=BxOS
Comment=The BxOS sound theme: KDE Ocean and Ubuntu Yaru, combined (CC-BY-SA-4.0)
Inherits=freedesktop
Directories=stereo

[stereo]
OutputProfile=stereo
THEME

{
	echo "# BxOS sound theme"
	echo
	echo "Licensed CC-BY-SA-4.0 (https://creativecommons.org/licenses/by-sa/4.0/). Built by tools/gen-sound-theme.sh: each sound is"
	echo "converted to 48 kHz stereo Ogg Vorbis, trimmed of leading silence and normalized. No other changes."
	echo
	echo "- Ocean sound theme (KDE Plasma), (c) 2023 Guilherme Marçal Silva, CC-BY-SA-4.0: https://invent.kde.org/plasma/ocean-sound-theme"
	echo "- Yaru sound theme (Ubuntu), (c) 2018 Mads Rosendahl, CC-BY-SA-4.0: https://github.com/ubuntu/yaru"
	echo
	echo "| Event | From |"
	echo "|---|---|"
	for event in $(printf '%s\n' "${!taken[@]}" | sort); do
		echo "| $event | ${taken[$event]^} |"
	done
} > "$out/CREDITS.md"

sox -t ogg "$out/stereo/desktop-login.oga" -b 16 "$root/assets/sounds/startup.wav"

echo "wrote $out: ${#taken[@]} sounds, and assets/sounds/startup.wav"
