#!/usr/bin/env bash
# `bxrig display ...` with fake hyprctl, kscreen-doctor, brightnessctl and noctalia. Usage: display-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/mons.json" <<'J'
[{"name":"eDP-1","description":"Laptop","width":2880,"height":1800,"refreshRate":120.0,"x":0,"y":0,"scale":1.5,"transform":0,"focused":true,"disabled":false,"availableModes":["2880x1800@120.00Hz","2880x1800@60.00Hz","1920x1200@120.00Hz"]},
 {"name":"DP-2","description":"Dell","width":2560,"height":1440,"refreshRate":59.95,"x":1920,"y":0,"scale":1.0,"transform":1,"focused":false,"disabled":false,"availableModes":["2560x1440@59.95Hz","1920x1080@60.00Hz","1920x1080@59.94Hz"]}]
J
cat > "$tmp/bin/hyprctl" <<'F'
#!/usr/bin/env bash
echo "hyprctl $*" >> "$LOG"
[[ "$1" == monitors ]] && cat "$MONS"
exit 0
F
printf '#!/usr/bin/env bash\necho "kscreen-doctor $*" >> "$LOG"\n[[ "$1" == -j ]] && cat "${KSC:-/dev/null}"\nexit 0\n' > "$tmp/bin/kscreen-doctor"
printf '#!/usr/bin/env bash\necho "brightnessctl $*" >> "$LOG"\n[[ "$1" == -m ]] && cat "${BRI:-/dev/null}"\nexit 0\n' > "$tmp/bin/brightnessctl"
printf '#!/usr/bin/env bash\necho "noctalia $*" >> "$LOG"\n' > "$tmp/bin/noctalia"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" MONS="${MONS:-$tmp/mons.json}" KSC="${KSC:-}" BRI="${BRI:-}" BXRIG_BACKLIGHT_DIR="${BXRIG_BACKLIGHT_DIR:-$tmp/nobacklight}" "$@"; }
hypr() { run env HYPRLAND_INSTANCE_SIGNATURE=x "$@"; }
plasma() { run env XDG_CURRENT_DESKTOP=KDE "$@"; }
code() { set +e; hypr "$@" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
has() { grep -qF -- "$1" "$LOG"; }
mon="$tmp/cfg/bxrig/theme/monitors.lua"
monhas() { grep -qF -- "$1" "$mon"; }

hypr "$binary" display list --json | jq -e '(.data.monitors | length == 2) and .data.monitors[0].internal and (.data.monitors[1].rotation == 90)' >/dev/null || fail 'list reads hyprctl monitors'
[[ "$(code "$binary" display nonsense)" == 2 ]] || fail 'usage exits 2'

# ---- scale, rotate, mode, position: one generated Lua file, then a reload ----
hypr "$binary" display scale DP-2 1.5 >/dev/null; monhas 'output = "DP-2"' && monhas 'scale = 1.5' && has 'hyprctl reload' || fail "scale: $(cat "$mon" 2>/dev/null)"
head -3 "$mon" | grep -q '^return {' || grep -q '^return {' "$mon" || fail 'the file returns a table'
hypr "$binary" display rotate DP-2 270 >/dev/null; monhas 'transform = 3' || fail 'rotate 270 is transform 3'
hypr "$binary" display rotate DP-2 0 >/dev/null; ! monhas 'transform' || fail 'rotate 0 drops the transform'
hypr "$binary" display mode DP-2 1920x1080@60 >/dev/null; monhas 'mode = "1920x1080@60"' || fail 'mode'
hypr "$binary" display position DP-2 2880x0 >/dev/null; monhas 'position = "2880x0"' || fail 'position'
hypr "$binary" display scale eDP-1 auto >/dev/null; monhas 'scale = "auto"' || fail 'scale auto'
[[ "$(code "$binary" display scale DP-2 9)" == 2 && "$(code "$binary" display rotate DP-2 45)" == 2 && "$(code "$binary" display mode DP-2 big)" == 2 && "$(code "$binary" display position DP-2 left)" == 2 ]] || fail 'bad values exit 2'
[[ "$(code "$binary" display scale HDMI-9 1)" == 4 ]] || fail 'a monitor that is not there exits 4'
jq -e '.monitors["DP-2"].position == "2880x0"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'the choice is remembered'
hypr "$binary" display scale DP-2 2 --dry-run --json | jq -e '.dry_run and (.data.applied.desktop | test("would write"))' >/dev/null || fail 'dry run'
jq -e '.monitors["DP-2"].scale == "1.5"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'dry run saved something'

# ---- mirror: the laptop panel to every external monitor ----
: > "$LOG"; hypr "$binary" display mirror on >/dev/null; monhas 'output = "DP-2", mode = "preferred"' && monhas 'mirror = "eDP-1"' || fail "mirror on: $(cat "$mon")"
hypr "$binary" display mirror off >/dev/null; ! monhas 'mirror =' || fail 'mirror off'

# ---- the laptop panel ----
hypr "$binary" display laptop off >/dev/null; monhas 'output = "eDP-1", disabled = true' || fail "laptop off: $(cat "$mon")"
hypr "$binary" display laptop on >/dev/null; ! monhas 'disabled' || fail 'laptop on'
jq 'del(.[1])' "$tmp/mons.json" > "$tmp/one.json"
set +e; MONS="$tmp/one.json" hypr "$binary" display laptop off >/dev/null 2>&1; c=$?; set -e; [[ $c == 4 ]] || fail "the only monitor cannot be turned off ($c)"

# ---- without Hyprland the file is written and nothing reloads ----
: > "$LOG"; run "$binary" display scale DP-2 1.25 --json | jq -e '.data.applied.desktop == "written"' >/dev/null || fail 'written without Hyprland'
! has 'hyprctl reload' || fail 'reload without Hyprland'


# ---- modes, size on the desktop ----
hypr "$binary" display list --json | jq -e '(.data.monitors[0].logical == {"width":1920,"height":1200}) and (.data.monitors[1].logical == {"width":1440,"height":2560}) and .data.monitors[0].current == "2880x1800@120" and .data.monitors[1].current == "2560x1440@59.95"' >/dev/null || fail "list has the size on the desktop and the current mode: $(hypr "$binary" display list --json | jq -c '.data.monitors | map({logical,current})')"
hypr "$binary" display modes DP-2 --json | jq -e '(.data.modes | map(.value)) == ["2560x1440@59.95","1920x1080@60","1920x1080@59.94"]' >/dev/null || fail 'modes lists what the screen offers'
[[ "$(code "$binary" display modes HDMI-9)" == 4 && "$(code "$binary" display modes)" == 2 ]] || fail 'modes: unknown screen 4, no name 2'

# ---- arrange: the position comes from the sizes (DP-2 is turned: 1440 wide, 2560 high on the desktop) ----
hypr "$binary" display arrange DP-2 right-of eDP-1 --json | jq -e '.data.applied.position == "1920x0"' >/dev/null || fail 'right of the laptop is at its width'
hypr "$binary" display arrange DP-2 left-of eDP-1 --json | jq -e '.data.applied.position == "-1440x0"' >/dev/null || fail 'left of the laptop is at minus its own width'
hypr "$binary" display arrange DP-2 above eDP-1 --json | jq -e '.data.applied.position == "0x-2560"' >/dev/null || fail 'above is at minus its own height'
hypr "$binary" display arrange DP-2 below eDP-1 --json | jq -e '.data.applied.position == "0x1200"' >/dev/null || fail 'below is at the laptop height'
monhas 'position = "0x1200"' || fail 'arrange writes the position'
# a screen placed on top of another pushes it away, in the direction of the move (a third screen sits right of DP-2 at 3360x0)
jq '. + [(.[1] | .name = "HDMI-A-1" | .width = 1920 | .height = 1080 | .x = 3360 | .transform = 0)]' "$tmp/mons.json" > "$tmp/three.json"
MONS="$tmp/three.json" hypr "$binary" display arrange eDP-1 right-of DP-2 --json | jq -e '.data.applied.position == "3360x0" and (.data.applied.moved == [{"name":"HDMI-A-1","position":"5280x0"}])' >/dev/null || fail 'arrange pushes the screen it covers out of the way'
jq -e '.monitors["HDMI-A-1"].position == "5280x0"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'the pushed position is remembered'
MONS="$tmp/three.json" hypr "$binary" display arrange HDMI-A-1 right-of DP-2 --json | jq -e '.data.applied.moved == []' >/dev/null || fail 'nothing to push when nothing is covered'
[[ "$(code "$binary" display arrange DP-2 beside eDP-1)" == 2 && "$(code "$binary" display arrange DP-2 above DP-2)" == 2 && "$(code "$binary" display arrange DP-2 above HDMI-9)" == 4 ]] || fail 'arrange: bad side or itself 2, unknown screen 4'

# ---- revert: back to what was saved before the last change, and forward again ----
hypr "$binary" display reset >/dev/null; hypr "$binary" display arrange DP-2 right-of eDP-1 >/dev/null; hypr "$binary" display arrange DP-2 below eDP-1 >/dev/null
jq -e '.monitors["DP-2"].position == "0x1200"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'below saved'
hypr "$binary" display revert >/dev/null; jq -e '.monitors["DP-2"].position == "1920x0"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'revert goes back one change'
hypr "$binary" display revert >/dev/null; jq -e '.monitors["DP-2"].position == "0x1200"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'revert again goes forward'
rm -f "$tmp/cfg/bxrig/display-prev.json"; [[ "$(code "$binary" display revert)" == 4 ]] || fail 'nothing to revert is exit 4'

# ---- layout: laptop only, extend, mirror, external only ----
hypr "$binary" display reset >/dev/null
hypr "$binary" display layout laptop >/dev/null; monhas 'output = "DP-2", disabled = true' && ! monhas 'output = "eDP-1", disabled' || fail "laptop only turns the monitors off: $(cat "$mon")"
hypr "$binary" display layout external >/dev/null; monhas 'output = "eDP-1", disabled = true' && ! monhas 'output = "DP-2", disabled' || fail "external only turns the laptop off: $(cat "$mon")"
jq -e '.laptop == "off"' "$tmp/cfg/bxrig/display.json" >/dev/null || fail 'external only remembers the laptop is off'
hypr "$binary" display layout extend >/dev/null; ! monhas 'disabled' && ! monhas 'mirror =' || fail "extend turns everything on: $(cat "$mon")"
hypr "$binary" display layout mirror >/dev/null; monhas 'mirror = "eDP-1"' || fail 'mirror layout'
hypr "$binary" display layout extend >/dev/null; ! monhas 'mirror =' || fail 'extend ends the mirror'
[[ "$(code "$binary" display layout sideways)" == 2 ]] || fail 'a bad layout is exit 2'
set +e; MONS="$tmp/one.json" hypr "$binary" display layout extend >/dev/null 2>&1; c1=$?; MONS="$tmp/one.json" hypr "$binary" display layout laptop >/dev/null 2>&1; c2=$?; set -e
[[ $c1 == 4 && $c2 == 0 ]] || fail "with one screen extend is exit 4 ($c1) and laptop only is fine ($c2)"

# ---- Plasma reads kscreen-doctor -j ----
cat > "$tmp/ksc.json" <<'J'
{"outputs":[{"name":"eDP-1","enabled":true,"priority":1,"scale":2.0,"rotation":1,"pos":{"x":0,"y":0},"currentModeId":"a","modes":[{"id":"a","size":{"width":2560,"height":1600},"refreshRate":120.0},{"id":"b","size":{"width":1920,"height":1200},"refreshRate":60.0}]},
 {"name":"HDMI-A-1","enabled":true,"priority":2,"scale":1.0,"rotation":8,"pos":{"x":1280,"y":0},"currentModeId":"c","modes":[{"id":"c","size":{"width":1920,"height":1080},"refreshRate":59.94}]}]}
J
KSC="$tmp/ksc.json" plasma "$binary" display list --json | jq -e '(.data.monitors | length == 2) and (.data.monitors[0].logical == {"width":1280,"height":800}) and (.data.monitors[1].rotation == 270) and (.data.monitors[1].current == "1920x1080@59.94") and .data.monitors[0].internal' >/dev/null || fail "plasma list: $(KSC="$tmp/ksc.json" plasma "$binary" display list --json | head -c 400)"
KSC="$tmp/ksc.json" plasma "$binary" display arrange HDMI-A-1 right-of eDP-1 --json | jq -e '.data.applied.position == "1280x0"' >/dev/null || fail 'plasma arrange'

# ---- brightness: read the level ----
mkdir -p "$tmp/bl/intel_backlight"; echo 12000 > "$tmp/bl/intel_backlight/brightness"; echo 24000 > "$tmp/bl/intel_backlight/max_brightness"
BXRIG_BACKLIGHT_DIR="$tmp/bl" run "$binary" display brightness --json | jq -e '.data.percent == 50 and .data.via == "sysfs" and .data.device == "intel_backlight"' >/dev/null || fail 'brightness reads sysfs'
printf 'intel_backlight,backlight,6000,25%%,24000\nplatform::kbd,leds,1,100%%,1\n' > "$tmp/bri.txt"
BRI="$tmp/bri.txt" run "$binary" display brightness --json | jq -e '.data.percent == 25 and .data.via == "brightnessctl"' >/dev/null || fail 'brightness reads brightnessctl -m (a backlight, not a keyboard light)'
[[ "$(code "$binary" display brightness)" == 4 ]] || fail 'no backlight is exit 4'

# ---- Plasma: kscreen-doctor, no file ----
rm -f "$mon"; : > "$LOG"
plasma "$binary" display scale DP-2 1.5 >/dev/null; has 'kscreen-doctor output.DP-2.enable output.DP-2.scale.1.5' || fail "kscreen: $(cat "$LOG")"
plasma "$binary" display rotate DP-2 90 >/dev/null; has 'output.DP-2.rotation.left' || fail 'plasma rotation'
[[ ! -e "$mon" ]] || fail 'plasma wrote a Hyprland file'

# ---- brightness ----
: > "$LOG"; run "$binary" display brightness up >/dev/null; has 'noctalia msg brightness-up' || fail 'brightness up via Noctalia'
run "$binary" display brightness set 40 >/dev/null; has 'brightnessctl set 40%' || fail 'brightness set'
[[ "$(code "$binary" display brightness set 500)" == 2 ]] || fail 'bad brightness'
mv "$tmp/bin/noctalia" "$tmp/n.off"; run "$binary" display brightness down >/dev/null; has 'brightnessctl set 5%-' || fail 'brightness falls back to brightnessctl'; mv "$tmp/n.off" "$tmp/bin/noctalia"

# ---- apply and reset ----
: > "$LOG"; hypr "$binary" display apply >/dev/null; has 'hyprctl reload' || fail 'apply'
hypr "$binary" display reset >/dev/null; jq -e '(.monitors | length) == 0' "$tmp/cfg/bxrig/display.json" >/dev/null && ! monhas 'output' || fail 'reset'
hypr "$binary" keys render hyprland 2>/dev/null | grep -q 'theme/monitors.lua' || run "$binary" keys render hyprland | grep -q 'theme/monitors.lua' || fail 'bxrig.lua loads monitors.lua'
echo "display-test: ok"
