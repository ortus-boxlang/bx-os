#!/usr/bin/env bash
# `bxos theme list|show|set|mode|status|random|next` with fake desktop tools. Usage: theme-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/state"; export LOG="$tmp/log"; : > "$LOG"
logger() { printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n%s\n' "$1" "${2:-}" > "$tmp/bin/$1"; }
for t in noctalia hyprctl; do logger $t; done
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }

# list: 21 bundled themes (11 BxOS: 6 dark, 5 light; 10 from Omarchy), both origins, nothing current yet
run "$binary" theme list --json | jq -e '.ok and (.data.themes | length == 24) and (.data.themes | map(select(.valid)) | length == 24) and (.data.themes | map(select(.light)) | map(.name) | sort == ["bxos-contrast-light","bxos-dawn","bxos-light","bxos-mint","bxos-paper","bxos-sky","catppuccin-latte","flexoki-light","rose-pine"])' >/dev/null || fail 'list'
run "$binary" theme show bxos | grep -q 'accent #00ff78' || fail 'show'
[[ "$(code "$binary" theme show nope)" == 4 ]] || fail 'unknown theme exits 4'
[[ "$(code "$binary" theme set nope)" == 4 ]] || fail 'set unknown exits 4'
[[ "$(code "$binary" theme set bxos --mode=purple)" == 2 ]] || fail 'bad mode exits 2'
[[ "$(code "$binary" theme)" == 2 ]] || fail 'usage exits 2'

# dry run changes nothing
run "$binary" theme set catppuccin --dry-run --json | jq -e '.dry_run and (.data.files | length == 23)' >/dev/null || fail 'dry run plan'
[[ ! -e "$tmp/cfg" ]] || fail 'dry run wrote files'

# set a dark theme: files, then the desktop is told
run "$binary" theme set catppuccin >/dev/null
for f in noctalia/palettes/BxOSTheme.json bxos/theme/ghostty bxos/theme/kitty.conf bxos/theme/alacritty.toml bxos/theme/foot.ini bxos/theme/hypr.lua btop/themes/bxos.theme; do [[ -s "$tmp/cfg/$f" ]] || fail "missing $f"; done
[[ -s "$tmp/state/bxos/current/theme/neovim.lua" ]] && grep -q 'catppuccin-mocha' "$tmp/state/bxos/current/theme/neovim.lua" || fail 'neovim.lua for the current theme'
jq -e '.version == 2 and .dark.primary == "#89b4fa" and .light.surface == "#1e1e2e"' "$tmp/cfg/noctalia/palettes/BxOSTheme.json" >/dev/null || fail 'palette content'
grep -q 'background = #1e1e2e' "$tmp/cfg/bxos/theme/ghostty" && grep -q '^palette = 15=#cdd6f4' "$tmp/cfg/bxos/theme/ghostty" || fail 'ghostty content'
grep -q 'rgba(89b4faee)' "$tmp/cfg/bxos/theme/hypr.lua" || fail 'hypr accent'
grep -q 'noctalia msg color-scheme-set custom BxOSTheme' "$LOG" && grep -q 'noctalia msg theme-mode-set dark' "$LOG" || fail "noctalia: $(cat "$LOG")"
grep -q 'noctalia msg config-set lockscreen.tint_color' "$LOG" && grep -q 'noctalia msg config-set lockscreen.wallpaper' "$LOG" || fail "the lock screen follows the theme: $(cat "$LOG")"
jq -e '.name == "catppuccin" and .mode == "theme"' "$tmp/cfg/bxos/theme.json" >/dev/null || fail 'state file'

# the same theme again: nothing rewritten; a light theme sets light; Hyprland reloads
run "$binary" theme set catppuccin --json | jq -e '(.data.written | length == 0) and (.data.unchanged | length == 23)' >/dev/null || fail 'second set is a no-op'
: > "$LOG"; HYPRLAND_INSTANCE_SIGNATURE=x run "$binary" theme set catppuccin-latte --json | jq -e '.data.applied_mode == "light" and .data.hyprland == "reloaded"' >/dev/null || fail 'light theme and Hyprland'
grep -q 'noctalia msg theme-mode-set light' "$LOG" && grep -q 'hyprctl reload' "$LOG" || fail "light: $(cat "$LOG")"

# bundled BxOS themes bring a wallpaper from the XDG library; --keep-wallpaper skips it
mkdir -p "$tmp/home/.local/share/bxos/wallpapers"; : > "$LOG"
# every bundled theme has its own wallpaper: fetched from a local copy (checked against its SHA-256) when missing
BXOS_WALLPAPER_DIR="$root/assets/wallpapers" run "$binary" theme set bxos-cyan >/dev/null; grep -q "noctalia msg wallpaper-set $tmp/home/.local/share/bxos/wallpapers/bxos-themes/bxos-cyan.webp" "$LOG" || fail "wallpaper: $(cat "$LOG")"
cmp "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/bxos-cyan.webp" "$root/assets/wallpapers/bxos-themes/bxos-cyan.webp" || fail "the wallpaper copy differs"
# a copy that does not match its SHA-256 is never used: no file, no wallpaper change
mkdir -p "$tmp/bad/bxos-themes"; echo nope > "$tmp/bad/bxos-themes/nord.webp"; rm -f "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/nord.webp"; : > "$LOG"
BXOS_WALLPAPER_DIR="$tmp/bad" BXOS_BASE_URL=http://127.0.0.1:9 run "$binary" theme set nord >/dev/null; [[ ! -e "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/nord.webp" ]] || fail "a bad copy was used"; ! grep -q "wallpaper-set" "$LOG" || fail "wallpaper changed with no good copy"
: > "$LOG"; run "$binary" theme set bxos-cyan --keep-wallpaper >/dev/null; ! grep -q wallpaper-set "$LOG" || fail 'keep wallpaper'

# mode: pinned, auto, back to the theme's own
: > "$LOG"; run "$binary" theme mode light >/dev/null; grep -q 'noctalia msg theme-mode-set light' "$LOG" || fail 'mode light'
run "$binary" theme mode auto >/dev/null; grep -q 'theme-mode-set auto' "$LOG" || fail 'mode auto'
jq -e '.mode == "auto" and .name == "bxos-cyan"' "$tmp/cfg/bxos/theme.json" >/dev/null || fail 'mode kept in state'
run "$binary" theme set catppuccin >/dev/null; jq -e '.mode == "auto"' "$tmp/cfg/bxos/theme.json" >/dev/null || fail 'a pinned mode survives set'
run "$binary" theme mode theme >/dev/null; jq -e '.mode == "theme"' "$tmp/cfg/bxos/theme.json" >/dev/null || fail 'mode theme'
[[ "$(code "$binary" theme mode sideways)" == 2 ]] || fail 'bad mode value'

# status, next, random
run "$binary" theme status --json | jq -e '.data.name == "catppuccin" and (.data.files | map(select(.state == "clean")) | length == 23)' >/dev/null || fail 'status'
run "$binary" theme next --json | jq -e '.ok and .data.theme != "catppuccin"' >/dev/null || fail 'next'
before="$(jq -r .name "$tmp/cfg/bxos/theme.json")"; run "$binary" theme random >/dev/null; [[ "$(jq -r .name "$tmp/cfg/bxos/theme.json")" != "$before" ]] || fail 'random picks another theme'

# Noctalia absent: files still written, the note says so
mv "$tmp/bin/noctalia" "$tmp/noctalia.off"
run "$binary" theme set nord --json | jq -e '.ok and (.data.noctalia == "skipped" or .data.noctalia == "not running")' >/dev/null || fail 'no noctalia is not an error'
mv "$tmp/noctalia.off" "$tmp/bin/noctalia"

# a theme found on disk (Omarchy user folder) beats a bundled one with the same name and works in the named-colour format
mkdir -p "$tmp/cfg/omarchy/themes/mine/backgrounds"
cat > "$tmp/cfg/omarchy/themes/mine/colors.toml" <<'TOML'
mode = "light"
accent = "#112233"
background = "#fafafa"
foreground = "#202020"
red = "#d00000"
green = "#00a000"
yellow = "#c0a000"
blue = "#0000d0"
magenta = "#a000a0"
cyan = "#00a0a0"
TOML
: > "$tmp/cfg/omarchy/themes/mine/backgrounds/1.png"
run "$binary" theme list --json | jq -e '.data.themes | map(select(.name == "mine" and .origin == "omarchy" and .light)) | length == 1' >/dev/null || fail 'omarchy theme on disk is listed'
: > "$LOG"; run "$binary" theme set mine --json | jq -e '.data.applied_mode == "light"' >/dev/null || fail 'set an Omarchy theme'
grep -q "wallpaper-set $tmp/cfg/omarchy/themes/mine/backgrounds/1.png" "$LOG" || fail 'its own backgrounds are used'
echo "accent = nope" > "$tmp/cfg/omarchy/themes/mine/colors.toml"
[[ "$(code "$binary" theme set mine)" == 4 ]] || fail 'an invalid theme is rejected before anything is written'

# a terminal config of yours without the include gets a hint, never an edit; with the include it is quiet
mkdir -p "$tmp/cfg/ghostty" "$tmp/cfg/btop"; echo 'font-size = 12' > "$tmp/cfg/ghostty/config"; printf 'color_theme = "Default"\nupdate_ms = 1500\n' > "$tmp/cfg/btop/btop.conf"
run "$binary" theme set nord --json | jq -e '(.data.hints | length == 1) and (.data.hints[0] | test("ghostty: add .config-file = \\?"))' >/dev/null || fail "hints: $(run "$binary" theme set nord --json | jq -c .data.hints)"
[[ "$(cat "$tmp/cfg/ghostty/config")" == 'font-size = 12' ]] || fail 'your ghostty config was edited'
# btop: only color_theme and theme_background change in your btop.conf; your other settings stay
grep -qx 'color_theme = "bxos"' "$tmp/cfg/btop/btop.conf" || fail "btop.conf color_theme not set: $(cat "$tmp/cfg/btop/btop.conf")"
grep -qx 'theme_background = True' "$tmp/cfg/btop/btop.conf" || fail 'btop.conf theme_background not added'
grep -qx 'update_ms = 1500' "$tmp/cfg/btop/btop.conf" || fail 'btop.conf lost your setting'
[[ "$(grep -c color_theme "$tmp/cfg/btop/btop.conf")" == 1 ]] || fail 'btop.conf color_theme duplicated'
echo "config-file = ?$tmp/cfg/bxos/theme/ghostty" >> "$tmp/cfg/ghostty/config"
run "$binary" theme set nord --json | jq -e '.data.hints | length == 0' >/dev/null || fail 'no hints once the includes are there'
rm -rf "$tmp/cfg/ghostty" "$tmp/cfg/btop"
# btop: no btop.conf yet, one is created that selects the theme
run "$binary" theme set nord --json >/dev/null
grep -qx 'color_theme = "bxos"' "$tmp/cfg/btop/btop.conf" || fail 'btop.conf not created'
rm -rf "$tmp/cfg/btop"

# install from git (fake git: the clone is an Omarchy-format folder), import from a folder, remove
cat > "$tmp/bin/git" <<'FAKE'
#!/usr/bin/env bash
echo "git $*" >> "$LOG"
if [[ "$1" == clone ]]; then
  dest="${@: -1}"; mkdir -p "$dest/.git" "$dest/backgrounds"
  printf 'accent = "#ff8800"\nbackground = "#101010"\nforeground = "#eeeeee"\nred = "#ff0000"\ngreen = "#00ff00"\nyellow = "#ffff00"\nblue = "#0000ff"\nmagenta = "#ff00ff"\ncyan = "#00ffff"\n' > "$dest/colors.toml"
  echo 'return { { "LazyVim/LazyVim", opts = { colorscheme = "habamax" } } }' > "$dest/neovim.lua"
  [[ -n "${THEME_FAKE_BAD:-}" ]] && echo 'accent = nope' > "$dest/colors.toml"
  [[ -n "${THEME_FAKE_LINK:-}" ]] && ln -s /etc/passwd "$dest/evil"
  true
fi
FAKE
chmod +x "$tmp/bin/git"
[[ "$(code "$binary" theme install http://example.com/omarchy-x-theme)" == 2 ]] || fail 'only https urls'
[[ "$(code "$binary" theme install 'https://example.com/a;rm -rf')" == 2 ]] || fail 'url characters are checked'
run "$binary" theme install https://github.com/someone/omarchy-sunset-theme --json | jq -e '.ok and .data.theme == "sunset"' >/dev/null || fail 'install names the theme from the repository'
[[ -s "$tmp/cfg/bxos/themes/sunset/colors.toml" && ! -e "$tmp/cfg/bxos/themes/sunset/.git" ]] || fail 'the theme is copied without .git'
[[ -s "$tmp/cfg/bxos/nvim-themes/sunset.lua" ]] || fail 'its neovim.lua is synced for the editor'
run "$binary" theme list --json | jq -e '.data.themes | map(select(.name == "sunset" and .origin == "user")) | length == 1' >/dev/null || fail 'installed theme is listed as yours'
[[ "$(code "$binary" theme install https://github.com/someone/omarchy-sunset-theme)" == 4 ]] || fail 'installing over an existing theme exits 4'
run "$binary" theme install https://github.com/someone/omarchy-sunset-theme --force >/dev/null || fail '--force replaces it'
THEME_FAKE_BAD=1 run "$binary" theme install https://github.com/someone/omarchy-bad-theme >/dev/null 2>&1 && fail 'an invalid theme must be rejected'
[[ ! -e "$tmp/cfg/bxos/themes/bad" ]] || fail 'an invalid theme was copied'
[[ "$(THEME_FAKE_LINK=1 bash -c '. /dev/null; set +e; env HOME="$0" BXOS_CONFIG_HOME="$1" BXOS_STATE_HOME="$2" PATH="$3:$PATH" LOG="$4" THEME_FAKE_LINK=1 "$5" theme install https://github.com/someone/omarchy-link-theme >/dev/null 2>&1; echo $?' "$tmp/home" "$tmp/cfg" "$tmp/state" "$tmp/bin" "$LOG" "$binary")" == 4 ]] || fail 'symlinks in a theme are rejected'
run "$binary" theme set sunset >/dev/null; grep -q 'ff8800' "$tmp/cfg/noctalia/palettes/BxOSTheme.json" || fail 'the installed theme can be set'
[[ "$(code "$binary" theme remove sunset)" == 4 ]] || fail 'the current theme cannot be removed'
run "$binary" theme set nord >/dev/null
mkdir -p "$tmp/mine2"; cp "$tmp/cfg/bxos/themes/sunset/colors.toml" "$tmp/mine2/"
run "$binary" theme import "$tmp/mine2" --name=ember >/dev/null; [[ -s "$tmp/cfg/bxos/themes/ember/colors.toml" ]] || fail 'import'
[[ "$(code "$binary" theme import "$tmp/mine2" --name='Bad Name')" == 2 ]] || fail 'bad names exit 2'
[[ "$(code "$binary" theme import "$tmp/nope")" == 4 ]] || fail 'import of a missing folder exits 4'
run "$binary" theme remove sunset >/dev/null; [[ ! -e "$tmp/cfg/bxos/themes/sunset" && ! -e "$tmp/cfg/bxos/nvim-themes/sunset.lua" ]] || fail 'remove'
[[ "$(code "$binary" theme remove nord)" == 4 ]] || fail 'a bundled theme cannot be removed'
[[ "$(code "$binary" theme remove nope)" == 4 ]] || fail 'unknown theme exits 4'

# the wider machine: GTK, Qt, tmux, fzf, launchers
run "$binary" theme set catppuccin >/dev/null
grep -q '@define-color window_bg_color #1e1e2e' "$tmp/cfg/gtk-4.0/gtk.css" || fail 'gtk4 css'
grep -q 'set -g status-style' "$tmp/cfg/bxos/theme/tmux.conf" || fail 'tmux conf'

# theme vscode: plan first, then plain-JSON merge with a backup; files with comments are left alone
mkdir -p "$tmp/cfg/Code/User" "$tmp/cfg/VSCodium/User"
echo '{"editor.fontSize": 14, "workbench.colorCustomizations": {"keep.me": "#123456"}}' > "$tmp/cfg/Code/User/settings.json"
printf '{\n // comment\n "a": 1,\n}\n' > "$tmp/cfg/VSCodium/User/settings.json"
[[ "$(code "$binary" theme vscode)" == 2 ]] || fail 'vscode plan without --yes exits 2'
grep -q 'keep.me' "$tmp/cfg/Code/User/settings.json" && ! grep -q 'editor.background' "$tmp/cfg/Code/User/settings.json" || fail 'vscode plan changed nothing'
run "$binary" theme vscode --yes --json | jq -e '.ok and (.data.files | length == 1) and (.data.skipped | length == 1)' >/dev/null || fail 'vscode apply'
jq -e '."editor.fontSize" == 14 and ."workbench.colorCustomizations"."keep.me" == "#123456" and ."workbench.colorCustomizations"."editor.background" == "#1e1e2e"' "$tmp/cfg/Code/User/settings.json" >/dev/null || fail 'vscode merge keeps other keys'
grep -q '// comment' "$tmp/cfg/VSCodium/User/settings.json" || fail 'vscode file with comments untouched'
rm -rf "$tmp/cfg/Code" "$tmp/cfg/VSCodium"; [[ "$(code "$binary" theme vscode --yes)" == 4 ]] || fail 'vscode without settings exits 4'
# the runner's icon theme: Rofi and Fuzzel get `icon-theme` (BXOS_ICON_THEME, else GTK, else the first installed fallback) so the section icons always show
mkdir -p "$tmp/share/icons/Papirus" "$tmp/share/icons/Adwaita" "$tmp/share/icons/Other"
run env BXOS_SHARE_DIR="$tmp/share" BXOS_ICON_THEME=Papirus "$binary" theme set bxos --yes >/dev/null || fail 'theme set with icon themes'
rasi="$(find "$tmp" -name rofi.rasi | head -1)"
grep -q 'configuration { icon-theme: "Papirus"; }' "$rasi" || fail "rofi.rasi names the icon theme (Papirus before Adwaita): $(head -3 "$rasi")"
grep -qx 'icon-theme=Papirus' "$(find "$tmp" -path '*fuzzel/fuzzel.ini' | head -1)" || fail 'fuzzel.ini names the icon theme'
run env BXOS_SHARE_DIR="$tmp/share" BXOS_ICON_THEME=Other "$binary" theme set bxos --yes >/dev/null || fail 'theme set with BXOS_ICON_THEME'
grep -q 'icon-theme: "Other"' "$rasi" || fail 'BXOS_ICON_THEME wins'
run env BXOS_SHARE_DIR="$tmp/share" BXOS_ICON_THEME=NotInstalled "$binary" theme set bxos --yes >/dev/null
grep -Eq 'icon-theme: "(Papirus|Adwaita)"' "$rasi" || fail 'an icon theme that is not installed is ignored'
rm -rf "$tmp/share"
run env BXOS_SHARE_DIR="$tmp/share" "$binary" theme set bxos --yes >/dev/null
grep -Eq 'icon-theme: "(hicolor|Adwaita)"' "$rasi" || fail 'no icon theme at all: hicolor'
# bxos-retro: a neon theme that names a font; the font is applied only when it is installed
run "$binary" theme show bxos-retro | grep -q 'accent #ff2ec4' || fail 'retro theme shows its accent'
run "$binary" theme set bxos-retro --dry-run --json | jq -e '.data.font.id == "sharetech" and .data.font.package == "ttf-sharetech-mono-nerd" and (.data.font.installed | not)' >/dev/null || fail 'retro dry run names the font (not installed)'
run "$binary" theme set bxos-retro --dry-run | grep -q 'appearance font install sharetech' || fail 'the plan says how to install the font'
run "$binary" theme set nord --dry-run --json | jq -e '.data | has("font") | not' >/dev/null || fail 'a theme without a font has no font step'
: > "$LOG"; printf '#!/usr/bin/env bash\necho "ShareTechMono Nerd Font"\n' > "$tmp/bin/fc-list"; chmod +x "$tmp/bin/fc-list"
run env BXOS_SELF="$binary" "$binary" theme set bxos-retro --json | jq -e '.data.font.applied == true' >/dev/null || fail 'retro applies its font when installed'
grep -q "noctalia msg config-set shell.font_family 'ShareTechMono Nerd Font'" "$LOG" || fail "the font reaches Noctalia: $(cat "$LOG")"
rm -f "$tmp/bin/fc-list"
# banner: five rows, plain in a pipe, the three theme colours in json
[[ "$(run "$binary" banner | wc -l)" == 5 ]] && ! run "$binary" banner | grep -q $'\033' || fail 'banner is five plain lines in a pipe'
run "$binary" banner --json | jq -e '.data.height == 5 and (.data.colors == ["#ff2ec4","#ff2ec4","#19e6ff"])' >/dev/null || fail "banner colours follow the current theme: $(run "$binary" banner --json)"
# the look: every bundled theme carries a look.toml; `theme set` applies it through the appearance commands, --keep-look leaves your settings alone
run "$binary" theme look nord --json | jq -e '.data.look.bar.style == "clear" and .data.look.dock.mode == "smart" and (.data.look.island | has("at-rest"))' >/dev/null || fail 'theme look'
[[ "$(code "$binary" theme look nope)" == 4 ]] || fail 'look of an unknown theme exits 4'
for n in $(run "$binary" theme list --json | jq -r '.data.themes[] | select(.origin == "bundled") | .name'); do run "$binary" theme look "$n" --json | jq -e '.data.look.bar.position and .data.look.dock.background and .data.look.island["at-rest"]' >/dev/null || fail "look of $n"; done
rm -rf "$tmp/cfg/bxos/appearance.json" "$tmp/cfg/bxos/island.json"
BXOS_SELF="$binary" run "$binary" theme set gruvbox --json | jq -e '(.data.look.applied | length == 9) and (.data.look.notes | length == 0)' >/dev/null || fail 'look applied'
jq -e '.bar.style == "clear" and .bar.layout == "standard" and .dock.mode == "smart"' "$tmp/cfg/bxos/appearance.json" >/dev/null || fail 'look saved in the appearance state'
jq -e '.rest_weather == "icon-temp"' "$tmp/cfg/bxos/island.json" >/dev/null || fail 'look saved in the island settings'
BXOS_SELF="$binary" run "$binary" appearance bar style glassy >/dev/null; BXOS_SELF="$binary" run "$binary" theme set gruvbox --keep-look >/dev/null
jq -e '.bar.style == "glassy"' "$tmp/cfg/bxos/appearance.json" >/dev/null || fail '--keep-look left the bar style alone'

echo "theme tests passed"
