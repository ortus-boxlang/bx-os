#!/usr/bin/env bash
# `bxos appearance ...` with fake noctalia, hyprctl, fc-list, pacman and sudo. Usage: appearance-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
export BXOS_WALLPAPER_DIR="$root/assets/wallpapers" BXOS_BASE_URL=http://127.0.0.1:9   # the theme wallpapers come from the checkout, never the network
mkdir -p "$tmp/bin" "$tmp/home/Pictures/BxOS" "$tmp/fake/installed"; export LOG="$tmp/log"; : > "$LOG"
for t in noctalia hyprctl; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; done
printf '#!/usr/bin/env bash\necho "self $*" >> "$LOG"\n' > "$tmp/self"
printf '#!/usr/bin/env bash\ncat "$FAKE/fonts" 2>/dev/null\n' > "$tmp/bin/fc-list"
stub_sudo_log
# a session bus with two tray items (busctl answers the watcher list, then each item's Id and Title)
cat > "$tmp/bin/busctl" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  *RegisteredStatusNotifierItems*) echo 'as 2 ":1.5/StatusNotifierItem" "org.kde.StatusNotifierItem-7-1/StatusNotifierItem"' ;;
  *:1.5*Id) echo 's "fake-steam"' ;;
  *:1.5*Title) echo 's "Steam"' ;;
  *-7-1*Id) echo 's "fake-dropbox"' ;;
  *-7-1*Title) echo 's "Dropbox"' ;;
  *) exit 1 ;;
esac
FAKE
cat > "$tmp/bin/pacman" <<'FAKE'
#!/usr/bin/env bash
echo "pacman $*" >> "$LOG"
I="$FAKE/installed"
case "$1" in
  -Qq) ls "$I" ;;
  -Q) exit 1 ;;
  -Si) [[ "$2" == ttf-* ]] && { echo "Repository : extra"; echo "Name : $2"; exit 0; } || exit 1 ;;
  -S) shift; for a in "$@"; do [[ $a == -* ]] || touch "$I/$a"; done ;;
esac
FAKE
stub_id
printf '#!/usr/bin/env bash\necho x86_64\n' > "$tmp/bin/uname"; printf 'ID=cachyos\n' > "$tmp/os"
chmod +x "$tmp/bin"/* "$tmp/self"
printf 'CaskaydiaMono Nerd Font,CaskaydiaMono NF\nJetBrainsMono Nerd Font,JetBrainsMono NF\nIosevka Nerd Font,Iosevka NF\n' > "$tmp/fake/fonts"
run() { env HOME="$tmp/home" USER=dev BXOS_OS_RELEASE="$tmp/os" BXOS_STATE_HOME="$tmp/state" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_SELF="$tmp/self" PATH="$tmp/bin:$PATH" LOG="$LOG" FAKE="$tmp/fake" "$@"; }
hypr() { run env HYPRLAND_INSTANCE_SIGNATURE=x "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
look="$tmp/cfg/bxos/theme/look.lua"
lookhas() { grep -qF -- "$1" "$look"; }

run "$binary" appearance status --json | jq -e '.ok and .data.layout == ""' >/dev/null || fail 'status on a fresh machine'
[[ "$(code "$binary" appearance)" == 2 && "$(code "$binary" appearance nonsense)" == 2 ]] || fail 'usage exits 2'

# ---- the bar (Noctalia config-set, values are TOML; the starter's bar is called main) ----
run "$binary" appearance bar position bottom >/dev/null; has "noctalia msg config-set bar.main.position 'bottom'" || fail "bar position: $(cat "$LOG")"
[[ "$(code "$binary" appearance bar position middle)" == 2 ]] || fail 'bad position'
: > "$LOG"; run "$binary" appearance bar style glassy >/dev/null
has 'noctalia msg config-set bar.main.background_opacity 0.55' && has 'noctalia msg config-set bar.main.compositor_blur true' || fail "bar glassy: $(cat "$LOG")"
run "$binary" appearance bar style clear >/dev/null; has 'bar.main.background_opacity 0.0' || fail 'bar clear'
run "$binary" appearance bar style opaque >/dev/null; has 'bar.main.background_opacity 1.0' || fail 'bar opaque'
: > "$LOG"; run "$binary" appearance bar clock iso >/dev/null; has "noctalia msg config-set widget.clock.format '{:%Y-%m-%d %H:%M}'" || fail "clock: $(cat "$LOG")"
run "$binary" appearance bar clock sunday-12h >/dev/null; has "widget.clock.format '{:%A %-I:%M %p}'" || fail 'clock 12h'
[[ "$(code "$binary" appearance bar clock nope)" == 2 ]] || fail 'unknown clock exits 2'
: > "$LOG"; run "$binary" appearance bar battery on >/dev/null; has 'widget.battery.show_label true' && has "widget.battery.label_content 'percent'" || fail 'battery on'
run "$binary" appearance bar battery off >/dev/null; has 'widget.battery.show_label false' || fail 'battery off'
: > "$LOG"; run "$binary" appearance bar hide >/dev/null; has 'noctalia msg bar-hide' || fail 'bar hide'
run "$binary" appearance bar toggle >/dev/null; has 'noctalia msg bar-toggle' || fail 'bar toggle'
run "$binary" appearance bar clock iso --dry-run --json | jq -e '.dry_run and (.data.applied.noctalia | test("config-set widget.clock.format"))' >/dev/null || fail 'dry run'

# ---- the dock ----
: > "$LOG"; run "$binary" appearance dock mode autohide >/dev/null; has 'config-set dock.enabled true' && has 'config-set dock.auto_hide true' && has 'config-set dock.show_dots true' && has 'config-set dock.reserve_space false' && has 'config-set dock.auto_hide_reveal_delay_ms 50' || fail 'dock autohide'
run "$binary" appearance dock mode always >/dev/null; has 'config-set dock.auto_hide false' || fail 'dock always'
run "$binary" appearance dock mode off >/dev/null; has 'config-set dock.enabled true' && has 'config-set dock.auto_hide true' || fail 'dock off is autohide, not disabled'
: > "$LOG"; run "$binary" appearance dock seed >/dev/null; has "config-set dock.pinned" && has "bxos-apps" && has "bxos-controlcenter" || fail "dock seed pins the six apps"
# the seeded list also goes into config.toml, so it is there after a restart: here the default browser is Firefox, not the fallback Brave
c4="$tmp/cfg4"; printf '#!/usr/bin/env bash\necho firefox.desktop\n' > "$tmp/bin/xdg-settings"; chmod +x "$tmp/bin/xdg-settings"
run env BXOS_CONFIG_HOME="$c4" "$binary" appearance dock seed >/dev/null
python3 -c 'import sys,tomllib; p=tomllib.load(open(sys.argv[1],"rb"))["dock"]["pinned"]; sys.exit(0 if p[2]=="firefox" and p[0]=="bxos-apps" else 1)' "$c4/noctalia/config.toml" || fail "dock seed writes its list into config.toml: $(grep -n pinned "$c4/noctalia/config.toml" 2>/dev/null)"
rm -f "$tmp/bin/xdg-settings"
# the dock mode reaches config.toml too (it was dropped before: barDefaults had no dockMode)
run env BXOS_CONFIG_HOME="$c4" "$binary" appearance dock mode always >/dev/null; run env BXOS_CONFIG_HOME="$c4" "$binary" appearance bar layout standard --yes >/dev/null
sed -n '/^\[dock\]/,/^\[/p' "$c4/noctalia/config.toml" | grep -q '^smart_auto_hide = false' && sed -n '/^\[dock\]/,/^\[/p' "$c4/noctalia/config.toml" | grep -q '^auto_hide = false' || fail "dock mode always is in config.toml: $(sed -n '/^\[dock\]/,/^\[/p' "$c4/noctalia/config.toml" | grep auto_hide)"
# Noctalia installed but not running (an image build): no answer is "saved only", not "failed:"
cp "$tmp/bin/noctalia" "$tmp/noctalia.keep"; printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp/bin/noctalia"; chmod +x "$tmp/bin/noctalia"
run env BXOS_CONFIG_HOME="$c4" "$binary" appearance dock seed --json | jq -e '(.data.applied.noctalia | startswith("saved only")) and (.data.applied.noctalia | test("failed") | not)' >/dev/null || fail "a silent Noctalia is saved only: $(run env BXOS_CONFIG_HOME="$c4" "$binary" appearance dock seed --json | jq -c .data)"
mv "$tmp/noctalia.keep" "$tmp/bin/noctalia"
: > "$LOG"; run "$binary" appearance panels solid >/dev/null; has "config-set shell.panel.transparency_mode 'solid'" || fail "panels solid: $(cat "$LOG")"
[[ "$(run "$binary" appearance panels status --json | jq -r .data.value)" == solid ]] || fail 'panels status says solid'
: > "$LOG"; run "$binary" appearance panels glass >/dev/null; has "transparency_mode 'glass'" || fail 'panels glass'
[[ "$(code "$binary" appearance panels nope)" == 2 ]] || fail 'unknown panels mode exits 2'
: > "$LOG"; run "$binary" appearance dock mode smart >/dev/null; has 'config-set dock.smart_auto_hide true' && has 'config-set dock.auto_hide false' || fail 'dock smart hides when a window is on the workspace'
: > "$LOG"; run "$binary" appearance bar mode smart >/dev/null; has 'config-set bar.main.smart_auto_hide true' && has 'config-set bar.main.auto_hide false' || fail 'bar smart'
: > "$LOG"; run "$binary" appearance bar mode autohide >/dev/null; has 'config-set bar.main.auto_hide true' && has 'config-set bar.main.smart_auto_hide false' || fail 'bar autohide'
[[ "$(code "$binary" appearance bar mode sometimes)" == 2 ]] || fail 'a bad bar mode exits 2'
run "$binary" appearance dock position left >/dev/null; has "config-set dock.position 'left'" || fail 'dock position'
run "$binary" appearance dock show >/dev/null; has 'noctalia msg dock-show' || fail 'dock show'

# ---- the windows and animations: one generated Lua file for Hyprland, then a reload ----
: > "$LOG"; hypr "$binary" appearance windows gaps off >/dev/null
lookhas 'gaps_in = 0' && lookhas 'gaps_out = 0' && lookhas 'border_size = 0' && lookhas 'return {' || fail "gaps off: $(cat "$look" 2>/dev/null)"
has 'hyprctl reload' || fail 'hyprctl reload after a look change'
hypr "$binary" appearance windows corners sharp >/dev/null; lookhas 'rounding = 0' && has 'config-set shell.corner_radius_scale 0' || fail 'corners sharp'
hypr "$binary" appearance windows corners rounded >/dev/null; lookhas 'rounding = 14' && has 'config-set shell.corner_radius_scale 1' || fail 'corners rounded'
hypr "$binary" appearance windows corners theme >/dev/null; ! lookhas 'rounding' || fail 'corners theme removes the override'
hypr "$binary" appearance windows opacity glassy >/dev/null; lookhas 'active_opacity = 0.8' && lookhas 'blur = { enabled = true }' || fail 'opacity glassy'
hypr "$binary" appearance windows opacity opaque >/dev/null; lookhas 'active_opacity = 1.0' && lookhas 'enabled = false' || fail 'opacity opaque'
hypr "$binary" appearance windows one-window-ratio on >/dev/null; lookhas 'single_window_aspect_ratio = { 1, 1 }' || fail 'one-window ratio'
hypr "$binary" appearance windows gaps on >/dev/null; ! lookhas 'gaps_in' || fail 'gaps on removes the override'
hypr "$binary" appearance animations off >/dev/null; lookhas 'animations = { enabled = false }' && has 'config-set shell.animation.enabled false' || fail 'animations off'
hypr "$binary" appearance animations on >/dev/null; ! lookhas 'animations' || fail 'animations on'
[[ "$(code "$binary" appearance windows gaps maybe)" == 2 && "$(code "$binary" appearance animations sometimes)" == 2 ]] || fail 'bad window values exit 2'
# the file is the one the managed Hyprland module loads
run "$binary" keys render hyprland | grep -q 'theme/look.lua' || fail 'bxos.lua loads look.lua'
# without Hyprland the file is written and nothing is reloaded
: > "$LOG"; run "$binary" appearance windows gaps off --json | jq -e '.data.applied.hyprland == "written"' >/dev/null || fail 'no Hyprland: written'
! has 'hyprctl reload' || fail 'reload without Hyprland'
run "$binary" appearance windows gaps off --dry-run --json | jq -e '.dry_run and (.data.applied.hyprland | test("would write"))' >/dev/null || fail 'windows dry run'

# ---- layout: floating is a saved default for new windows too, not only a one-time workspace toggle ----
hypr "$binary" appearance layout scrolling >/dev/null; lookhas 'layout = "scrolling"' && lookhas 'float = false' || fail 'layout scrolling'
: > "$LOG"; run "$binary" appearance layout floating --dry-run --json | jq -e '.dry_run and .data.value == "floating" and (.data.applied.windows | test("layout float")) and (.data.applied.hyprland | test("would write"))' >/dev/null || fail 'floating dry run explains both changes'
! has 'self layout float' || fail 'floating dry run floated windows'
run "$binary" appearance status --json | jq -e '.data.layout == "scrolling"' >/dev/null || fail 'floating dry run changed the saved layout'
: > "$LOG"; hypr "$binary" appearance layout floating --json | jq -e '.data.value == "floating" and .data.applied.windows == "floated" and .data.applied.hyprland == "reloaded"' >/dev/null || fail 'layout floating output'
has 'self layout float' && has 'hyprctl reload' || fail 'layout floating floats current windows and reloads the default'
lookhas 'name = "bxos-floating"' && lookhas 'float = true' || fail 'floating writes the new-window rule'
run "$binary" appearance status --json | jq -e '.data.layout == "floating"' >/dev/null || fail 'floating is remembered'
hypr "$binary" appearance apply >/dev/null; lookhas 'float = true' || fail 'appearance apply keeps the floating default'
[[ "$(code "$binary" appearance layout masonry)" == 2 ]] || fail 'bad layout'
hypr "$binary" appearance windows style mac >/dev/null; lookhas 'name = "bxos-floating-size"' && lookhas 'size = { 875, 600 }' && lookhas 'center = true' && lookhas 'float = true' || fail 'style mac floats with a uniform size'
run "$binary" appearance status --json | jq -e '.data.layout == "floating" and .data.windows.chrome == "mac" and .data.windows.style == "mac"' >/dev/null || fail 'style mac is remembered'
hypr "$binary" appearance windows size large >/dev/null; lookhas 'size = { 1100, 760 }' || fail 'windows size large'
hypr "$binary" appearance windows chrome windows >/dev/null; run "$binary" appearance status --json | jq -e '.data.windows.chrome == "windows"' >/dev/null || fail 'windows chrome'
hypr "$binary" appearance windows style mac >/dev/null; lookhas 'hl.plugin.load' && lookhas 'bar_buttons_alignment = "left"' && lookhas 'rgb(ff5f57)' && lookhas 'rgb(28c840)' || fail 'style mac writes the left dots'
lookhas "bxos-no-bar-tiled" || fail "tiled windows get no bar"
hypr "$binary" appearance windows style windows >/dev/null; lookhas 'bar_buttons_alignment = "right"' && ! lookhas 'rgb(ff5f57)' || fail 'style windows writes right buttons'
hypr "$binary" appearance windows style tiling >/dev/null; ! lookhas 'hyprbars' || fail 'tiling has no title bars'
hypr "$binary" appearance windows style tiling >/dev/null; ! lookhas 'bxos-floating-size' && lookhas 'float = false' || fail 'style tiling drops the floating size'
[[ "$(code "$binary" appearance windows style cosmic)" == 2 ]] || fail 'bad style'
gtk3="$tmp/cfg/gtk-3.0/settings.ini"; gtk4="$tmp/cfg/gtk-4.0/settings.ini"
mkdir -p "$tmp/cfg/gtk-3.0"; printf '[Settings]\ngtk-theme-name=Adwaita\n' > "$gtk3"
hypr "$binary" appearance windows chrome mac >/dev/null
grep -qx 'gtk-decoration-layout=close,minimize,maximize:' "$gtk3" && grep -qx 'gtk-decoration-layout=close,minimize,maximize:' "$gtk4" && grep -qx 'gtk-theme-name=Adwaita' "$gtk3" || fail "mac chrome writes the GTK left buttons and keeps other keys: $(cat "$gtk3")"
hypr "$binary" appearance windows style windows >/dev/null
grep -qx 'gtk-decoration-layout=:minimize,maximize,close' "$gtk3" && [[ "$(grep -c decoration-layout "$gtk3")" == 1 ]] || fail "windows style rewrites the GTK layout once: $(cat "$gtk3")"
hypr "$binary" appearance windows chrome none >/dev/null
! grep -q decoration-layout "$gtk3" "$gtk4" && grep -qx 'gtk-theme-name=Adwaita' "$gtk3" || fail 'chrome none removes the GTK layout'
[[ "$(code "$binary" appearance windows chrome blue)" == 2 ]] || fail 'bad chrome'

hypr "$binary" appearance layout columns >/dev/null; lookhas 'layout = "master"' && lookhas 'master = { orientation = "center", mfact = 0.34 }' && lookhas 'float = false' || fail 'layout columns is the centred master and turns off float-by-default'
hypr "$binary" appearance layout master >/dev/null; lookhas 'layout = "master"' && ! lookhas 'orientation' || fail 'layout master drops the centring'
hypr "$binary" appearance layout monocle >/dev/null; lookhas 'layout = "monocle"' || fail 'layout monocle'
# ---- snapping: on by default (in the keys module), `windows snap off` writes it off ----
hypr "$binary" appearance windows snap off >/dev/null; lookhas 'snap = { enabled = false }' || fail 'windows snap off'
hypr "$binary" appearance windows snap on >/dev/null; ! lookhas 'snap' || fail 'windows snap on leaves the default'
[[ "$(code "$binary" appearance windows snap maybe)" == 2 ]] || fail 'bad snap value'

# ---- the font: list, install, set (Noctalia + the terminal starters you have not changed) ----
run "$binary" appearance font list --json | jq -e '(.data.fonts | length == 15) and (.data.fonts | map(select(.id == "cascadia" and .installed)) | length == 1) and (.data.fonts | map(select(.id == "victor" and (.installed | not))) | length == 1)' >/dev/null || fail 'font list'
[[ "$(code "$binary" appearance font victor)" == 4 ]] || fail 'a font that is not installed exits 4'
[[ "$(code "$binary" appearance font install nope)" == 2 ]] || fail 'unknown font id'
run "$binary" appearance font install victor --yes >/dev/null; has 'pacman -S --needed --noconfirm ttf-victor-mono-nerd' || fail "font install: $(cat "$LOG")"
run "$binary" setup terminal --yes >/dev/null 2>&1 || fail "setup terminal: $(run "$binary" setup terminal --yes 2>&1 | tail -3)"
grep -q 'font-family = JetBrainsMono Nerd Font' "$tmp/cfg/ghostty/config" || fail 'the ghostty starter has the default font'
: > "$LOG"; run "$binary" appearance font cascadia --json | jq -e '.data.value == "CaskaydiaMono Nerd Font" and (.data.applied.terminals | test("updated"))' >/dev/null || fail "font set: $(run "$binary" appearance font cascadia --json)"
has "config-set shell.font_family 'CaskaydiaMono Nerd Font'" || fail 'noctalia font'
grep -q 'font-family = CaskaydiaMono Nerd Font' "$tmp/cfg/ghostty/config" || fail 'the terminal starter follows the font'
echo '# mine' >> "$tmp/cfg/ghostty/config"
run "$binary" appearance font iosevka --json | jq -e '.data.notes | map(test("ghostty")) | any' >/dev/null || fail 'a changed terminal config is kept and reported'
grep -q '^# mine' "$tmp/cfg/ghostty/config" && grep -q 'CaskaydiaMono' "$tmp/cfg/ghostty/config" || fail 'your ghostty config was rewritten'

# ---- the interface font and font rendering ----
printf 'Inter,Inter Display\n' >> "$tmp/fake/fonts"
run "$binary" appearance ui-font list --json | jq -e '(.data.fonts | map(select(.id == "inter" and .installed)) | length == 1) and (.data.fonts | map(select(.id == "noto" and (.installed | not))) | length == 1)' >/dev/null || fail 'ui-font list'
[[ "$(code "$binary" appearance ui-font noto)" == 4 ]] || fail 'an interface font that is not installed exits 4'
: > "$LOG"; run "$binary" appearance ui-font inter >/dev/null; has "config-set shell.font_family 'Inter'" || fail "ui-font: $(cat "$LOG")"
: > "$LOG"; run "$binary" appearance font cascadia --json | jq -e '.data.applied.noctalia | test("kept")' >/dev/null || fail 'the coding font keeps the interface font in the shell'
! has 'shell.font_family' || fail 'the coding font changed the shell font while an interface font is set'
run "$binary" appearance status --json | jq -e '.data.ui_font == "Inter" and .data.font == "CaskaydiaMono Nerd Font"' >/dev/null || fail 'status has both fonts'
rc="$tmp/cfg/fontconfig/conf.d/60-bxos-rendering.conf"
run "$binary" appearance font-rendering crisp --dry-run >/dev/null; [[ ! -e "$rc" ]] || fail 'font-rendering --dry-run wrote a file'
run "$binary" appearance font-rendering crisp >/dev/null; grep -q '<const>hintslight</const>' "$rc" || fail 'font-rendering crisp writes the fontconfig file'
run "$binary" appearance font-rendering status --json | jq -e '.data.rendering == "crisp"' >/dev/null || fail 'font-rendering status'
run "$binary" appearance font-rendering default >/dev/null; [[ ! -e "$rc" ]] || fail 'font-rendering default removes the file BxOS wrote'
run "$binary" appearance font-rendering sharp >/dev/null; echo '<!-- mine -->' >> "$rc"
run "$binary" appearance font-rendering default >/dev/null; [[ -e "$rc" ]] || fail 'a rendering file you edited is kept'
[[ "$(code "$binary" appearance font-rendering blurry)" == 2 ]] || fail 'bad rendering exits 2'

# ---- backgrounds ----
: > "$tmp/home/Pictures/BxOS/nord.jpg"; : > "$tmp/home/Pictures/BxOS/notes.txt"
run "$binary" appearance background list --json | jq -e '.data.images | map(.name) | (index("nord.jpg") != null) and (index("notes.txt") == null)' >/dev/null || fail 'background list'
: > "$LOG"; run "$binary" appearance background set nord.jpg >/dev/null; has "noctalia msg wallpaper-set $tmp/home/Pictures/BxOS/nord.jpg" || fail "background set: $(cat "$LOG")"
run "$binary" appearance background next >/dev/null; has 'noctalia msg wallpaper-next' || fail 'next'
run "$binary" appearance background random >/dev/null; has 'noctalia msg wallpaper-random' || fail 'random'
[[ "$(code "$binary" appearance background set nothing.png)" == 4 ]] || fail 'unknown image exits 4'

# ---- the bar foundation: layout, dock on/off, app grid, battery percentage (they render ~/.config/noctalia/config.toml) ----
cfgtoml="$tmp/cfg2/noctalia/config.toml"   # its own config folder: the part above keeps its remembered settings for `apply`
tomlget() { python3 - "$cfgtoml" "$1" <<'PY'
import sys, tomllib
c = tomllib.load(open(sys.argv[1], 'rb'))
for k in sys.argv[2].split('.'): c = c[k]
print(c if not isinstance(c, list) else ' '.join(c))
PY
}
mkdir -p "$tmp/nopower" "$tmp/power/BAT0"; echo 78 > "$tmp/power/BAT0/capacity"; echo Discharging > "$tmp/power/BAT0/status"
# Two fake screens (EDID header, width and height in cm at bytes 21 and 22): eDP-1 is 31x17 cm (13.9 in), DP-1 is 60x34 cm (27.1 in).
edid() { local d="$tmp/drm/card1-$1"; mkdir -p "$d"; { printf '\x00\xff\xff\xff\xff\xff\xff\x00'; head -c 13 /dev/zero; printf "\\x$(printf %02x "$2")\\x$(printf %02x "$3")"; head -c 40 /dev/zero; } >"$d/edid"; }
edid eDP-1 31 17; edid DP-1 60 34
nopower() { run env BXOS_CONFIG_HOME="$tmp/cfg2" BXOS_POWER_DIR="$tmp/nopower" BXOS_DRM_DIR="$tmp/drm" "$@"; }
withpower() { run env BXOS_CONFIG_HOME="$tmp/cfg2" BXOS_POWER_DIR="$tmp/power" BXOS_DRM_DIR="$tmp/drm" "$@"; }
nopower "$binary" appearance bar layout status --json | jq -e '.data.layout == "standard" and .data.dock == true and .data.battery == false and (.data.zones.end | last) == "bxos-clock"' >/dev/null || fail 'layout status: Standard by default'
c3="$tmp/cfg3"; run env BXOS_CONFIG_HOME="$c3" "$binary" appearance panels solid >/dev/null; run env BXOS_CONFIG_HOME="$c3" "$binary" appearance bar layout standard --yes >/dev/null; grep -q 'transparency_mode = "solid"' "$c3/noctalia/config.toml" || fail 'a re-rendered config keeps solid panels'; run env BXOS_CONFIG_HOME="$c3" "$binary" appearance panels glass >/dev/null; grep -q 'transparency_mode = "glass"' "$c3/noctalia/config.toml" || fail 'panels glass comes back after a re-render'
[[ "$(code "$binary" appearance bar layout)" == 2 && "$(code "$binary" appearance bar layout huge)" == 2 ]] || fail 'bad layout exits 2'
: > "$LOG"; rm -rf "$tmp/home/.local/share/noctalia/plugins"; nopower "$binary" appearance bar layout minimal --dry-run --json | jq -e '.dry_run and .data.config.state == "would-write" and .data.layout == "minimal"' >/dev/null || fail 'layout dry run'
[[ ! -e "$cfgtoml" ]] || fail 'a dry run wrote config.toml'
[[ ! -e "$tmp/home/.local/share/noctalia/plugins/security/plugin.toml" ]] || fail 'a dry run wrote plugin files'
nopower "$binary" appearance bar layout minimal --json | jq -e '.ok and .data.config.state == "written" and .data.layout == "minimal"' >/dev/null || fail "layout minimal: $(nopower "$binary" appearance bar layout minimal)"
[[ "$(tomlget bar.main.center)" == bxos-island && "$(tomlget bar.main.end)" == "tray bxos-net bxos-vol notifications bxos-quick bxos-clock" ]] || fail "minimal bar: $(grep -n '^center\|^end' "$cfgtoml")"
has 'noctalia msg config-reload' || fail 'a running Noctalia is told to reload'
for p in system dev security quick power clock agents; do [[ -f "$tmp/home/.local/share/noctalia/plugins/$p/plugin.toml" ]] || fail "the $p plugin file was not installed by the bar layout"; done
[[ -f "$tmp/home/.local/share/bxos/plates/bxos-menu.svg" && -f "$tmp/home/.local/share/bxos/plates/bxos-grid.svg" ]] || fail 'the plates were not written'
nopower "$binary" appearance bar layout status --json | jq -e '.data.layout == "minimal"' >/dev/null || fail 'the layout is remembered'
withpower "$binary" appearance bar layout dense --json | jq -e '.ok' >/dev/null || fail 'layout dense'
[[ "$(tomlget bar.main.center)" == "bxos-island weather" ]] && [[ "$(tomlget bar.main.start)" == "bxos-menu bxos-minimized workspaces active_window" ]] && tomlget bar.main.end | grep -q 'bxos-display battery notifications bxos-quick bxos-clock' || fail 'dense bar on a laptop'
nopower "$binary" appearance bar size status --json | jq -e '.data.size == "auto" and .data.resolved == "large" and .data.spec.thickness == 48 and (.data.sizes | length) == 4' >/dev/null || fail 'size status: auto by default'
[[ "$(code "$binary" appearance bar size)" == 2 && "$(code "$binary" appearance bar size huge)" == 2 ]] || fail 'bad size exits 2'
nopower "$binary" appearance bar size small --dry-run --json | jq -e '.dry_run and .data.size == "small"' >/dev/null || fail 'size dry run'
nopower "$binary" appearance bar size status --json | jq -e '.data.size == "auto"' >/dev/null || fail 'a dry run saved the size'
nopower "$binary" appearance bar size small --json | jq -e '.ok and .data.size == "small"' >/dev/null || fail "size small: $(nopower "$binary" appearance bar size small)"
[[ "$(tomlget bar.main.thickness)" == 42 && "$(tomlget bar.main.scale)" == 1.15 && "$(tomlget bar.main.widget_spacing)" == 8 ]] || fail "small bar: $(grep -n '^thickness\|^scale\|^widget_spacing' "$cfgtoml")"
nopower "$binary" appearance bar size xlarge --json | jq -e '.ok' >/dev/null || fail 'size xlarge'
[[ "$(tomlget bar.main.thickness)" == 52 && "$(tomlget bar.main.scale)" == 1.65 && "$(tomlget bar.main.padding)" == 18 ]] || fail "xlarge bar: $(grep -n '^thickness\|^scale\|^padding' "$cfgtoml")"
withpower "$binary" appearance bar size large --json | jq -e '.ok' >/dev/null || fail 'size large'
# auto: the 13.9 in laptop panel gets medium, the 27 in monitor stays large; pins win; a size for all screens clears the pins
nopower "$binary" appearance bar size auto --json | jq -e '.ok and .data.size == "auto"' >/dev/null || fail 'size auto'
[[ "$(tomlget bar.main.thickness)" == 48 && "$(tomlget bar.main.scale)" == 1.5 ]] || fail 'auto keeps large as the base'
[[ "$(tomlget bar.main.monitor.eDP-1.scale)" == 1.3 && "$(tomlget bar.main.monitor.eDP-1.match)" == eDP-1 && "$(tomlget bar.main.monitor.eDP-1.padding)" == 14 ]] || fail "auto: the small laptop panel gets medium: $(grep -n 'monitor' "$cfgtoml")"
! grep -q 'monitor."DP-1"' "$cfgtoml" || fail 'auto: the big monitor needs no block'
nopower "$binary" appearance bar size status --json | jq -e '([.data.screens[] | select(.name == "eDP-1")][0] | .size == "medium" and .source == "auto" and .inches == 13.9) and ([.data.screens[] | select(.name == "DP-1")][0].size == "large")' >/dev/null || fail "size status lists the screens: $(nopower "$binary" appearance bar size status)"
nopower "$binary" appearance bar size small DP-1 --json | jq -e '.ok' >/dev/null || fail 'pin DP-1'
[[ "$(tomlget bar.main.monitor.DP-1.thickness)" == 42 && "$(tomlget bar.main.monitor.eDP-1.scale)" == 1.3 ]] || fail 'a pin on one screen, auto on the other'
nopower "$binary" appearance bar size medium eDP-1 --json | jq -e '.ok' >/dev/null || fail 'pin eDP-1'
nopower "$binary" appearance bar size auto DP-1 --json | jq -e '.ok' >/dev/null || fail 'clear the DP-1 pin'
! grep -q 'monitor."DP-1"' "$cfgtoml" || fail 'a cleared pin leaves auto (large, no block)'
nopower "$binary" appearance bar size small --json | jq -e '.ok and .data.size == "small"' >/dev/null || fail 'size small for all'
nopower "$binary" appearance bar size status --json | jq -e '.data.pins == {}' >/dev/null || fail 'a size for all screens clears the pins'
! grep -q '^\[bar.main.monitor' "$cfgtoml" || fail 'an explicit size for all screens writes no screen blocks'
[[ "$(code "$binary" appearance bar size large a b)" == 2 ]] || fail 'too many words exit 2'
# refresh: writes config.toml again from the saved settings, saves nothing, never creates one
nopower "$binary" appearance bar refresh --json | jq -e '.ok and .data.refreshed == true' >/dev/null || fail 'bar refresh'
[[ "$(code "$binary" appearance bar refresh now)" == 2 ]] || fail 'refresh takes no words'
withpower "$binary" appearance bar size large >/dev/null
[[ "$(tomlget widget.battery.show_label)" == True && "$(tomlget widget.battery.label_content)" == percent ]] || fail 'the laptop battery shows the percentage'
[[ "$(tomlget widget.battery.actions.left)" == "panel-toggle bxos/connect:power" && "$(tomlget widget.battery.actions.right)" == "panel-toggle bxos/connect:power" ]] || fail 'the laptop battery opens the power panel (right click: the same)'
nopower "$binary" appearance bar layout standard >/dev/null; ! grep -q '^\[widget.battery\]' "$cfgtoml" || fail 'a desktop has no battery widget'
# the theme and wallpaper of the file survive a bar change
sed -i 's/^mode = "dark"/mode = "light"/' "$cfgtoml"
echo '# mine' >> "$cfgtoml"
[[ "$(nopower "$binary" appearance bar layout dense >/dev/null; echo $?)" == 2 ]] || fail 'a config.toml with your changes needs --yes'
nopower "$binary" appearance bar layout dense --yes >/dev/null || fail 'layout dense --yes'
[[ "$(tomlget theme.mode)" == light ]] || fail 'the theme mode was lost'
ls "$tmp/state/bxos/backups/noctalia/"*.bak >/dev/null 2>&1 || fail 'a backup of config.toml was kept'
# dock on|off|toggle|status: off autohides the dock; its Apps button stays in the dock
nopower "$binary" appearance dock status --json | jq -e '.data.dock == "on"' >/dev/null || fail 'dock status'
: > "$LOG"; nopower "$binary" appearance dock off --yes --json | jq -e '.ok and .data.value == "off"' >/dev/null || fail 'dock off'
[[ "$(tomlget dock.enabled)" == True && "$(tomlget dock.auto_hide)" == True && "$(tomlget dock.reserve_space)" == False && "$(tomlget dock.show_dots)" == True && "$(tomlget bar.main.start)" == "bxos-menu bxos-minimized workspaces active_window" ]] || fail "dock off is autohide: $(grep -n "^start\|^dock\|^enabled\|^auto_hide" "$cfgtoml" | head -8)"
has 'config-set dock.enabled true' && has 'config-set dock.auto_hide true' || fail 'dock off keeps the Noctalia layer in step'
nopower "$binary" appearance dock toggle --yes >/dev/null; [[ "$(tomlget dock.enabled)" == True && "$(tomlget bar.main.start)" == "bxos-menu bxos-minimized workspaces active_window" ]] || fail 'dock toggle turns it back on'
nopower "$binary" appearance dock mode autohide >/dev/null; nopower "$binary" appearance dock on --yes >/dev/null; [[ "$(tomlget dock.auto_hide)" == False ]] || fail 'dock on shows it instead of autohiding'
[[ "$(code "$binary" appearance dock sideways)" == 2 ]] || fail 'bad dock word'
# app grid
nopower "$binary" appearance appgrid status --json | jq -e '.data.appgrid == "launchpad"' >/dev/null || fail 'appgrid status'
nopower "$binary" appearance appgrid terminal --yes --json | jq -e '.ok and .data.appgrid == "terminal" and (.data.notes | any(test("only remembered")))' >/dev/null || fail 'appgrid terminal is only stored, and says so'
nopower "$binary" appearance appgrid status --json | jq -e '.data.appgrid == "terminal"' >/dev/null || fail 'appgrid is remembered'
[[ "$(tomlget shell.launcher.app_grid)" == True ]] || fail 'the launcher keeps the grid view'
nopower "$binary" appearance appgrid launchpad --yes >/dev/null || fail 'appgrid launchpad'
[[ "$(code "$binary" appearance appgrid list)" == 2 ]] || fail 'bad appgrid style'
# battery percentage
withpower "$binary" appearance battery-percent status --json | jq -e '.data.battery_percent == "on" and .data.battery_found' >/dev/null || fail 'battery-percent status'
: > "$LOG"; withpower "$binary" appearance battery-percent off --yes --json | jq -e '.ok and .data.value == "off"' >/dev/null || fail 'battery-percent off'
[[ "$(tomlget widget.battery.show_label)" == False ]] || fail 'battery-percent off is written'
has 'config-set widget.battery.show_label false' || fail 'battery-percent keeps the Noctalia layer in step'
withpower "$binary" appearance battery-percent on --yes >/dev/null; [[ "$(tomlget widget.battery.show_label)" == True ]] || fail 'battery-percent on'
nopower "$binary" appearance battery-percent on --yes --json | jq -e '.data.notes | any(test("no battery"))' >/dev/null || fail 'battery-percent on a desktop says there is no battery'
[[ "$(code "$binary" appearance battery-percent maybe)" == 2 ]] || fail 'bad battery-percent word'

# the chevron tray: the drawer is on by default, pinned icons stay in the bar
[[ "$(tomlget widget.tray.drawer)" == True ]] || fail 'the tray drawer is on by default'
nopower "$binary" appearance tray list --json | jq -e '.data.drawer and (.data.items | map(.id) == ["fake-steam","fake-dropbox"])' >/dev/null || fail 'tray list reads the items from the session bus'
: > "$LOG"; nopower "$binary" appearance tray pin fake-steam --yes --json | jq -e '.ok and .data.pinned == ["fake-steam"]' >/dev/null || fail 'tray pin'
[[ "$(tomlget widget.tray.pinned)" == "fake-steam" ]] || fail "tray pin is written: $(tomlget widget.tray.pinned)"
has "config-set widget.tray.pinned" || fail 'tray pin tells a running Noctalia'
nopower "$binary" appearance tray list --json | jq -e '.data.items | map(select(.pinned)) | map(.id) == ["fake-steam"]' >/dev/null || fail 'tray list marks the pinned item'
nopower "$binary" appearance tray unpin fake-steam --yes --json | jq -e '.data.pinned == []' >/dev/null || fail 'tray unpin'
nopower "$binary" appearance tray drawer off --yes >/dev/null; [[ "$(tomlget widget.tray.drawer)" == False ]] || fail 'tray drawer off'
nopower "$binary" appearance tray reset --yes >/dev/null; [[ "$(tomlget widget.tray.drawer)" == True ]] || fail 'tray reset'
[[ "$(code "$binary" appearance tray pin)" == 2 && "$(code "$binary" appearance tray drawer maybe)" == 2 ]] || fail 'bad tray words'

# ---- the Boxy icon: hide and show are saved (a backup keeps them); a muted plate follows the speech setting; a right click opens the menu ----
nopower "$binary" boxy icon status --json | jq -e '.ok and .data.shown == true and .data.muted == false' >/dev/null || fail 'the Boxy icon starts shown, not muted'
tomlget bar.main.end | grep -q 'tray bxos-boxy bxos-agents' || fail 'the Boxy icon is on the bar'
grep -q 'right = "panel-toggle bxos/launcher:boxymenu"' "$cfgtoml" || fail 'a right click opens the Boxy menu'
nopower "$binary" boxy icon hide --dry-run --json | jq -e '.dry_run and .data.shown == false' >/dev/null || fail 'icon hide dry run'
nopower "$binary" boxy icon status --json | jq -e '.data.shown == true' >/dev/null || fail 'a dry run saved the icon'
nopower "$binary" boxy icon hide --json | jq -e '.ok and .data.shown == false' >/dev/null || fail 'icon hide'
! tomlget bar.main.end | grep -q 'bxos-boxy' || fail 'a hidden Boxy icon is off the bar'
jq -e '.bar.boxy_icon == "off"' "$tmp/cfg2/bxos/appearance.json" >/dev/null || fail 'the hidden icon is saved in appearance.json'
nopower "$binary" appearance bar layout dense --json >/dev/null; ! tomlget bar.main.end | grep -q 'bxos-boxy' || fail 'a layout change keeps the icon hidden'
nopower "$binary" boxy icon toggle --json | jq -e '.data.shown == true' >/dev/null || fail 'icon toggle shows it again'
tomlget bar.main.end | grep -q 'bxos-boxy' || fail 'a shown Boxy icon is back on the bar'
[[ "$(code "$binary" boxy icon sideways)" == 2 ]] || fail 'a bad icon word exits 2'
grep -q 'bxos-boxy-muted' "$cfgtoml" && fail 'no muted plate before speech is set up'
mkdir -p "$tmp/cfg2/bxos"
nopower "$binary" boxy voice set --url=https://tts.test/v1/audio/speech --model=m --voice=v >/dev/null
nopower "$binary" boxy icon status --json | jq -e '.data.muted == true' >/dev/null || fail 'speech set up and off is muted'
grep -q 'bxos-boxy-muted.svg' "$cfgtoml" || fail 'a voice that is set up but off draws the muted plate'
nopower "$binary" boxy voice on >/dev/null
! grep -q 'bxos-boxy-muted' "$cfgtoml" || fail 'speech on draws the plain plate again'
nopower "$binary" boxy voice off >/dev/null
grep -q 'bxos-boxy-muted.svg' "$cfgtoml" || fail 'speech off draws the muted plate'
[[ -f "$tmp/home/.local/share/bxos/plates/bxos-boxy-muted.svg" ]] || fail 'the muted plate was written'
nopower "$binary" appearance bar size large --json >/dev/null

# ---- apply pushes what is remembered; no Noctalia is saved-only ----
: > "$LOG"; hypr "$binary" appearance apply >/dev/null
has "config-set bar.main.position 'bottom'" && has "config-set dock.position 'left'" && has "config-set shell.font_family 'Inter'" && has 'hyprctl reload' || fail "apply: $(cat "$LOG")"
mv "$tmp/bin/noctalia" "$tmp/noctalia.off"
run "$binary" appearance bar position top --json | jq -e '.ok and (.data.applied.noctalia != null)' >/dev/null || fail 'no Noctalia: saved only, not an error'
jq -e '.bar.position == "top"' "$tmp/cfg/bxos/appearance.json" >/dev/null || fail 'the choice is remembered'
mv "$tmp/noctalia.off" "$tmp/bin/noctalia"

# ---- generic bar and dock settings: get, set, background ----
: > "$LOG"
run "$binary" appearance bar get --json | jq -e '(.data.keys | length) > 10 and (.data.keys | map(select(.key=="thickness"))[0] | .kind == "number" and .min == 28 and .tab == "basic")' >/dev/null || fail 'bar get lists the settings with kind, limits and tab'
run "$binary" appearance bar set thickness 52 >/dev/null; has 'noctalia msg config-set bar.main.thickness 52' || fail "bar set number: $(cat "$LOG")"
run "$binary" appearance bar set background-opacity 0.3 >/dev/null; has 'noctalia msg config-set bar.main.background_opacity 0.3' || fail 'bar set decimal'
run "$binary" appearance bar set capsule on >/dev/null; has 'noctalia msg config-set bar.main.capsule true' || fail 'bar set bool'
run "$binary" appearance bar get thickness --json | jq -e '.data.keys[0].value == 52' >/dev/null || fail 'get shows what was set (remembered)'
[[ "$(code "$binary" appearance bar set thickness 500)" == 2 ]] || fail 'a number over its limit exits 2'
[[ "$(code "$binary" appearance bar set thickness wide)" == 2 ]] || fail 'a word for a number exits 2'
[[ "$(code "$binary" appearance bar set nonsense 1)" == 4 ]] || fail 'an unknown key exits 4'
[[ "$(code "$binary" appearance bar set capsule maybe)" == 2 ]] || fail 'a bad bool exits 2'
: > "$LOG"; run "$binary" appearance bar set thickness 60 --dry-run --json | jq -e '.dry_run == true' >/dev/null || fail 'set --dry-run'
! grep -qF 'config-set bar.main.thickness 60' "$LOG" || fail 'dry run must not run it'
: > "$LOG"; run "$binary" appearance dock set icon-size 44 >/dev/null; has 'noctalia msg config-set dock.icon_size 44' || fail 'dock set'
: > "$LOG"; run "$binary" appearance dock set auto-hide-reveal-delay-ms 200 >/dev/null; has 'noctalia msg config-set dock.auto_hide_reveal_delay_ms 200' || fail 'dock set underscore path'
: > "$LOG"; run "$binary" appearance dock set position left >/dev/null; has "noctalia msg config-set dock.position 'left'" || fail 'dock position goes through the position verb'
: > "$LOG"; run "$binary" appearance dock background clear >/dev/null
has 'config-set dock.background_opacity 0.0' && has 'config-set dock.compositor_blur false' && has 'config-set dock.shadow false' || fail "dock background clear: $(cat "$LOG")"
[[ "$(code "$binary" appearance dock background frosted)" == 2 ]] || fail 'an unknown dock background exits 2'
: > "$LOG"; run "$binary" appearance apply >/dev/null
has 'config-set bar.main.thickness 52' && has 'config-set dock.icon_size 44' && has 'config-set dock.background_opacity 0.0' || fail "apply pushes the remembered settings again: $(cat "$LOG")"
# bar legibility: capsules appear only when the wallpaper clashes with the theme mode (a smarter noctalia and a magick that prints a fixed brightness)
mkdir -p "$tmp/leg"; : > "$tmp/wall.png"
cat > "$tmp/leg/noctalia" <<'FAKE'
#!/usr/bin/env bash
echo "noctalia $*" >> "$LOG"
case "$2" in
  config-get) case "$3" in bar.main.background_opacity) echo 0.0 ;; bar.main.capsule) echo "${FAKE_CAPSULE:-false}" ;; esac ;;
  theme-mode-get) echo "${FAKE_MODE:-dark}" ;;
  wallpaper-get) echo "$FAKE_WALL" ;;
esac
FAKE
printf '#!/usr/bin/env bash\necho "${FAKE_LUM:-0.2}"\n' > "$tmp/leg/magick"; chmod +x "$tmp/leg"/*
leg() { run env PATH="$tmp/leg:$tmp/bin:$PATH" FAKE_WALL="$tmp/wall.png" "$@"; }
: > "$LOG"; FAKE_LUM=0.9 FAKE_MODE=dark leg "$binary" appearance bar legibility auto >/dev/null; has 'config-set bar.main.capsule true' || fail "a light wallpaper under a dark theme turns the capsules on: $(cat "$LOG")"
: > "$LOG"; FAKE_LUM=0.2 FAKE_MODE=dark FAKE_CAPSULE=true leg "$binary" appearance bar legibility refresh >/dev/null; has 'config-set bar.main.capsule false' || fail "a dark wallpaper under a dark theme turns them off: $(cat "$LOG")"
: > "$LOG"; FAKE_LUM=0.2 FAKE_MODE=light leg "$binary" appearance bar legibility refresh >/dev/null; has 'config-set bar.main.capsule true' || fail 'a dark wallpaper under a light theme turns them on'
: > "$LOG"; FAKE_LUM=0.2 FAKE_MODE=dark leg "$binary" appearance bar legibility always >/dev/null; has 'config-set bar.main.capsule true' || fail 'always keeps the capsules on'
: > "$LOG"; FAKE_LUM=0.9 FAKE_MODE=dark leg "$binary" appearance bar legibility off >/dev/null; ! has 'capsule true' || fail 'off never turns them on'
[[ "$(code "$binary" appearance bar legibility sometimes)" == 2 ]] || fail 'a bad legibility value exits 2'
# bar frost: the bar is frosted while a panel is open and goes back when the last one closes (a stateful fake noctalia keeps opacity and blur)
mkdir -p "$tmp/frost"
cat > "$tmp/frost/noctalia" <<'FAKE'
#!/usr/bin/env bash
echo "noctalia $*" >> "$LOG"
case "$2" in
  config-get) case "$3" in
    bar.main.background_opacity) cat "$FROST_DIR/op" 2>/dev/null || echo "${FAKE_OPACITY:-0.0}" ;;
    bar.main.compositor_blur) cat "$FROST_DIR/bl" 2>/dev/null || echo false ;;
  esac ;;
  config-set) case "$3" in bar.main.background_opacity) echo "$4" > "$FROST_DIR/op" ;; bar.main.compositor_blur) echo "$4" > "$FROST_DIR/bl" ;; esac ;;
esac
FAKE
chmod +x "$tmp/frost"/*; mkdir -p "$tmp/frostdir"
frost() { run env PATH="$tmp/frost:$tmp/bin:$PATH" FROST_DIR="$tmp/frostdir" "$@"; }
rm -f "$tmp/frostdir"/*
: > "$LOG"; frost "$binary" appearance bar frost on quick:icons >/dev/null
has 'config-set bar.main.background_opacity 0.8' && has 'config-set bar.main.compositor_blur true' || fail "frost on raises the bar: $(cat "$LOG")"
[[ "$(frost "$binary" appearance bar frost status --json | jq -r '.data.panels[0]')" == "quick:icons" ]] || fail 'frost status lists the open panel'
: > "$LOG"; frost "$binary" appearance bar frost on island:card >/dev/null; ! has 'config-set' || fail "a second panel does not touch the bar again: $(cat "$LOG")"
: > "$LOG"; frost "$binary" appearance bar frost off quick:icons >/dev/null; ! has 'config-set' || fail "closing one of two panels keeps the bar frosted: $(cat "$LOG")"
: > "$LOG"; frost "$binary" appearance bar frost off island:card >/dev/null
has 'config-set bar.main.background_opacity 0.0' && has 'config-set bar.main.compositor_blur false' || fail "the last panel closing restores the bar: $(cat "$LOG")"
[[ "$(frost "$binary" appearance bar frost status --json | jq -r '.data.frosted')" == "false" ]] || fail 'frost status is off after the last close'
rm -f "$tmp/frostdir"/*; : > "$LOG"; FAKE_OPACITY=1.0 frost "$binary" appearance bar frost on quick:icons >/dev/null; ! has 'config-set' || fail "a solid bar is left alone: $(cat "$LOG")"
frost "$binary" appearance bar frost off quick:icons >/dev/null
: > "$LOG"; frost "$binary" appearance bar frost off nothing-open >/dev/null; ! has 'config-set' || fail 'closing a panel that never opened changes nothing'
[[ "$(code "$binary" appearance bar frost on)" == 2 ]] || fail 'frost on without a panel exits 2'
[[ "$(code "$binary" appearance bar frost on 'Bad Id')" == 2 ]] || fail 'a bad panel id exits 2'
[[ "$(code "$binary" appearance bar frost status extra)" == 2 ]] || fail 'status takes no panel'
echo "appearance-test: ok"
