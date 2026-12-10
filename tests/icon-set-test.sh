#!/usr/bin/env bash
# `bxos appearance icons bxos|papirus|status`: the BxOS icon theme over Papirus-Dark, or Papirus alone. Fake gsettings, xfconf-query, pacman, sudo, id and a terminal.
# Usage: icon-set-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/cfg" "$tmp/data" "$tmp/fake"; export LOG="$tmp/log"; : > "$LOG"
stub_id; stub_sudo_log
for t in gsettings xfconf-query; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; done
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/ghostty"
cat > "$tmp/bin/pacman" <<'FAKE'
#!/usr/bin/env bash
echo "pacman $*" >> "$LOG"
case "$1" in
  -Q|-Qq) exit 1 ;;
  -S) mkdir -p "$XDG_DATA_HOME/icons/Papirus-Dark/16x16/apps"; printf '[Icon Theme]\nName=Papirus-Dark\nDirectories=16x16/apps\n' > "$XDG_DATA_HOME/icons/Papirus-Dark/index.theme" ;;
esac
FAKE
chmod +x "$tmp/bin"/*
printf 'com.mitchellh.ghostty.desktop\n' > "$tmp/cfg/xdg-terminals.list"
mkdir -p "$tmp/none"
# runs from an empty folder, so a source checkout's icon sets are not found
run() { ( cd "$tmp/none" && env HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" BXOS_SHARE_DIR="$tmp/none" BXOS_SELF=/opt/bxos/bxos XDG_CURRENT_DESKTOP=XFCE PATH="$tmp/bin:$PATH" LOG="$LOG" "$@" ); }
plan() { run "$@" || true; }
has() { grep -qF -- "$1" "$LOG"; }
theme="$tmp/data/icons/BxOS"

# status on a fresh machine
run "$binary" appearance icons status --json | jq -e '.ok and .data.set == "" and .data.bxos_installed == false and .data.papirus_installed == false' >/dev/null || fail 'fresh status'
[[ "$(code "$binary" appearance icons)" == 0 ]] || fail 'bare icons is status'
[[ "$(code "$binary" appearance icons nonsense)" == 2 && "$(code "$binary" appearance icons bxos extra)" == 2 ]] || fail 'usage exits 2'

# a plan changes nothing and names the package (Papirus-Dark is missing) and the files
[[ "$(code "$binary" appearance icons bxos)" == 2 ]] || fail 'no --yes is a plan (exit 2)'
[[ "$(code "$binary" appearance icons bxos --dry-run)" == 0 ]] || fail 'dry run exits 0'
plan "$binary" appearance icons bxos --json | jq -e '.exit == 2 and (.data.commands | join(" ") | contains("pacman -S --needed --noconfirm papirus-icon-theme")) and .data.theme == "BxOS"' >/dev/null || fail 'plan json'
plan "$binary" appearance icons bxos | grep -q "write the BxOS icon theme to $theme" || fail 'plan names the theme folder'
[[ ! -e "$theme" && ! -e "$tmp/cfg/qt6ct" ]] || fail "a plan or dry run wrote files"
! grep -qE "^(sudo pacman -S|gsettings set|xfconf-query)" "$LOG" || fail "a plan or dry run ran a change: $(cat "$LOG")"
[[ "$(MOCK_UID=0 code "$binary" appearance icons bxos --yes)" == 4 ]] || fail 'root exits 4'

# --yes: installs Papirus, writes the theme, sets GTK, Qt and the runner, remembers the set
mkdir -p "$tmp/cfg/gtk-3.0"; printf '[Settings]\ngtk-theme-name=adw-gtk3-dark\ngtk-font-name=Sans 10\n' > "$tmp/cfg/gtk-3.0/settings.ini"
[[ "$(code "$binary" appearance icons bxos --yes)" == 0 ]] || fail "icons bxos --yes: $(run "$binary" appearance icons bxos --yes 2>&1 | tail -3)"
has 'sudo pacman -S --needed --noconfirm papirus-icon-theme' || fail 'papirus was not installed'
cmp "$theme/index.theme" "$root/assets/icons/theme/BxOS/index.theme" || fail 'index.theme differs'
grep -q '^Inherits=Papirus-Dark,hicolor$' "$theme/index.theme" || fail 'Inherits'
cmp "$theme/256x256/apps/bxos-boxlang.png" "$root/assets/icons/theme/BxOS/256x256/apps/bxos-boxlang.png" || fail 'a PNG differs'
cmp "$theme/scalable/categories/bxos-develop.svg" "$root/assets/icons/theme/BxOS/scalable/categories/bxos-develop.svg" || fail 'an SVG differs'
grep -q 'MIT License' "$theme/LICENSE-Phosphor.txt" || fail 'the Phosphor licence is not installed'
[[ "$(find "$theme" -name '*.png' | wc -l)" == "$(find "$root/assets/icons/theme/BxOS" -name '*.png' | wc -l)" ]] || fail 'PNG count'
has "gsettings set org.gnome.desktop.interface icon-theme BxOS" || fail 'gsettings'
has "xfconf-query -c xsettings -p /Net/IconThemeName -n -t string -s BxOS" || fail 'xfconf on XFCE'
grep -qx 'gtk-icon-theme-name=BxOS' "$tmp/cfg/gtk-3.0/settings.ini" || fail 'gtk-3.0 settings.ini'
grep -qx 'gtk-theme-name=adw-gtk3-dark' "$tmp/cfg/gtk-3.0/settings.ini" && grep -qx 'gtk-font-name=Sans 10' "$tmp/cfg/gtk-3.0/settings.ini" || fail 'the other settings were lost'
grep -qx 'icon_theme=BxOS' "$tmp/cfg/qt6ct/qt6ct.conf" && grep -qx '\[Appearance\]' "$tmp/cfg/qt6ct/qt6ct.conf" || fail 'qt6ct'
jq -e '.icon_theme == "BxOS"' "$tmp/cfg/bxos/runner.json" >/dev/null || fail 'runner icon theme'
jq -e '.icons.set == "bxos"' "$tmp/cfg/bxos/appearance.json" >/dev/null || fail 'appearance.json icons.set'
run "$binary" appearance icons status --json | jq -e '.data.set == "bxos" and .data.bxos_installed and .data.bxos_current and .data.papirus_installed and .data.runner == "BxOS"' >/dev/null || fail 'status after'

# idempotent: a second run has nothing to install
: > "$LOG"
[[ "$(code "$binary" appearance icons bxos --yes)" == 0 ]] || fail 'second run'
! has 'pacman -S' || fail 'second run installed again'
plan "$binary" appearance icons bxos --json | jq -e '(.data.files | length) == 0 and (.data.commands | length) == 0' >/dev/null || fail 'a second plan still has files and commands'

# launchers follow the set
[[ "$(code "$binary" launchers on --yes)" == 0 ]] || fail 'launchers on'
apps="$tmp/data/applications"; dd="$tmp/data/desktop-directories"
grep -qx 'Icon=bxos-boxlang' "$apps/bxos-tui-boxlang.desktop" || fail "page icon with the bxos set: $(grep Icon "$apps/bxos-tui-boxlang.desktop")"
grep -qx 'Icon=bxos-wizard' "$apps/bxos-wizard.desktop" && grep -qx 'Icon=bxos-runner' "$apps/bxos-runner.desktop" && grep -qx 'Icon=bxos-control-center' "$apps/bxos-controlcenter.desktop" || fail 'wizard, runner, control center icons'
grep -qx 'Icon=bxos-develop' "$dd/bxos-develop.directory" && grep -qx 'Icon=bxos-system' "$dd/bxos-system.directory" && grep -qx 'Icon=bxos-look' "$dd/bxos-look.directory" || fail 'folder icons'
grep -qx 'Icon=bxos' "$dd/bxos.directory" || fail 'the BxOS folder keeps the laptop'
# every icon name a launcher uses exists in the theme
for n in $(grep -h '^Icon=bxos-' "$apps"/bxos-*.desktop "$dd"/*.directory | cut -d= -f2 | sort -u); do
	[[ -f "$theme/scalable/apps/$n.svg" || -f "$theme/scalable/categories/$n.svg" ]] || fail "launcher icon $n is not in the theme"
done

# papirus: Papirus-Dark alone, the launchers go back to the stock names, the theme files stay
: > "$LOG"
[[ "$(code "$binary" appearance icons papirus --yes)" == 0 ]] || fail 'papirus'
has "gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark" || fail 'gsettings papirus'
grep -qx 'gtk-icon-theme-name=Papirus-Dark' "$tmp/cfg/gtk-3.0/settings.ini" || fail 'gtk papirus'
grep -qx 'icon_theme=Papirus-Dark' "$tmp/cfg/qt6ct/qt6ct.conf" || fail 'qt papirus'
jq -e '.icon_theme == "Papirus-Dark"' "$tmp/cfg/bxos/runner.json" >/dev/null || fail 'runner papirus'
jq -e '.icons.set == "papirus"' "$tmp/cfg/bxos/appearance.json" >/dev/null || fail 'state papirus'
grep -qx 'Icon=bxos' "$apps/bxos-tui-boxlang.desktop" || fail 'page launcher back to the plain icon'
grep -qx 'Icon=system-run' "$apps/bxos-wizard.desktop" && grep -qx 'Icon=applications-development' "$dd/bxos-develop.directory" || fail 'stock names with papirus'
[[ -f "$theme/index.theme" ]] || fail 'papirus removed the BxOS theme files'
echo "icon set tests passed"
