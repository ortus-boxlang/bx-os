#!/usr/bin/env bash
# The Noctalia starter files through `config apply`: valid TOML and JSON, safe re-runs, drift. Usage: noctalia-config-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export BXOS_WALLPAPER_DIR="$root/assets/wallpapers" BXOS_BASE_URL=http://127.0.0.1:9   # the theme wallpapers come from the checkout, never the network
mkdir -p "$tmp/home" "$tmp/power"   # no battery: the starter leaves the battery widget out
run() { env HOME="$tmp/home" BXOS_POWER_DIR="$tmp/power" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" "$@"; }
run "$binary" config list | grep -q '^noctalia: missing' || fail 'config list shows noctalia as missing'
[[ "$(code "$binary" config apply noctalia)" == 2 ]] || fail 'apply without --yes exits 2'
[[ ! -e "$tmp/cfg/noctalia" ]] || fail 'apply without --yes wrote a file'
[[ "$(code "$binary" config apply noctalia --yes)" == 0 ]] || fail 'apply noctalia'
[[ "$(code "$binary" config apply noctalia-palette --yes)" == 0 ]] || fail 'apply noctalia-palette'
python3 - "$tmp/cfg/noctalia/config.toml" "$tmp/home" <<'PY' || fail 'config.toml is not valid TOML or lacks the expected keys'
import sys, tomllib
c = tomllib.load(open(sys.argv[1], 'rb'))
assert c['theme']['custom_palette'] == 'BxOS' and c['theme']['source'] == 'custom'
assert c['bar']['order'] == ['main'] and c['bar']['main']['position'] == 'top'
m = c['bar']['main']
# Standard: logo, clock, minimized drawer, workspaces, active window | island | ... quick settings (the grid button is in the dock)
assert m['start'] == ['bxos-menu', 'bxos-minimized', 'workspaces', 'active_window'] and m['center'] == ['bxos-island'] and m['end'][-2:] == ['bxos-quick', 'bxos-clock'] and 'battery' not in m['end'] and 'launcher' not in m['start']
assert 'keyboard_layout' in m['end'] and c['widget']['keyboard_layout']['hide_when_single_layout'] is True
assert 'bxos-keyboard' not in m['end'] and 'bxos/keyboard' not in c['plugins']['enabled']
assert c['widget']['bxos-clock']['type'] == 'bxos/clock:bar' and c['plugin_settings']['bxos/clock']['format'] == '%b %-d - %H:%M' and 'weather' not in c['plugin_settings']['bxos/clock']
assert c['plugin_settings']['bxos/power']['command'] == '/usr/local/bin/bxos'
assert c['widget']['bxos-menu']['type'] == 'custom_button' and c['widget']['bxos-menu']['actions']['left'] == 'panel-toggle bxos/launcher:menu' and c['widget']['bxos-menu']['actions']['right'] == 'panel-toggle bxos/help:menu'
assert c['widget']['bxos-minimized']['type'] == 'bxos/minimized:bar' and c['plugin_settings']['bxos/minimized']['command'] == '/usr/local/bin/bxos'
assert c['widget']['bxos-menu']['custom_image'].endswith('/plates/bxos-menu.svg')
assert m['capsule'] is False and 'capsule_border' not in m
assert m['background_opacity'] == 0.0 and m['compositor_blur'] is False and m['border_width'] == 0.0 and c['shell']['panel']['transparency_mode'] == 'glass'
assert c['dock']['enabled'] is True and c['dock']['auto_hide'] is False and c['dock']['smart_auto_hide'] is True and c['dock']['background_opacity'] == 0.0 and c['dock']['reserve_space'] is False and c['dock']['show_dots'] is True and c['dock']['auto_hide_reveal_delay_ms'] == 50 and c['dock']['launcher_position'] == 'none' and c['dock']['pinned'] == ['bxos-apps', 'io.github.lgse.Strata', 'brave-browser', 'com.mitchellh.ghostty', 'code', 'bxos-controlcenter'] and c['dock']['magnification'] is True
assert c['shell']['setup_wizard_enabled'] is False and c['shell']['launcher']['app_grid'] is True
assert 'bxos-agents' in m['end'] and 'bxos-quick' in m['end'] and 'caffeine' not in m['end']
assert 'bxos-boxy' in m['end'] and m['end'].index('bxos-boxy') + 1 == m['end'].index('bxos-agents') and c['widget']['bxos-boxy']['type'] == 'custom_button' and c['widget']['bxos-boxy']['actions']['left'] == 'panel-toggle bxos/launcher:boxy boxy'
assert c['widget']['bxos-boxy']['scale'] == 1.15 and c['widget']['bxos-boxy']['custom_image_colorize'] is False
assert c['widget']['bxos-boxy']['custom_image'].endswith('/bxos-boxy.svg')
assert c['notification']['filter_order'] == ['screenshot_saved'] and c['notification']['filter']['screenshot_saved']['show_toast'] is False
assert m['end'].index('bxos-dev') == m['end'].index('bxos-system') + 1 and c['widget']['bxos-dev']['type'] == 'bxos/dev:bar'
assert m['end'].index('bxos-security') == m['end'].index('bxos-dev') + 1 and m['end'][0] == 'tray' and c['widget']['bxos-security']['type'] == 'bxos/security:bar'
assert c['plugins']['enabled'] == ['bxos/clock', 'bxos/agents', 'bxos/system', 'bxos/quick', 'bxos/dev', 'bxos/power', 'bxos/minimized', 'bxos/active', 'bxos/security', 'bxos/launcher', 'bxos/capture', 'bxos/media', 'bxos/island', 'bxos/display', 'bxos/forcequit', 'bxos/connect', 'bxos/setup', 'bxos/boxy-settings', 'bxos/tour', 'bxos/help']
assert m['center'][0] == 'bxos-island' and c['widget']['bxos-island']['type'] == 'bxos/island:bar' and c['widget']['bxos-capture']['type'] == 'bxos/capture:bar'
assert c['widget']['bxos-system']['type'] == 'bxos/system:bar' and m['end'].index('screenshot') + 1 == m['end'].index('bxos-system') and m['end'][0] == 'tray'
assert c['notification']['group_by_app'] is True and c['notification']['border_color'] == 'primary'
assert c['wallpaper']['directory'] == sys.argv[2] + '/.local/share/bxos/wallpapers'
assert c['wallpaper']['default']['path'].endswith('/golden-horizons/04-the-last-light.webp')
PY
jq -e '.version == 2 and (.dark | has("primary","surface","hover")) and (.light | has("primary")) and (.dark.terminal.normal | length) == 8' "$tmp/cfg/noctalia/palettes/BxOS.json" >/dev/null || fail 'palette is not valid or lacks keys'
run "$binary" config list | grep -q '^noctalia: clean' || fail 'config list shows noctalia clean'
echo '# mine' >> "$tmp/cfg/noctalia/config.toml"
[[ "$(code "$binary" config apply noctalia --yes)" == 8 ]] || fail 'drift exits 8 without --force'
[[ "$(code "$binary" config apply noctalia --yes --force)" == 0 ]] || fail '--force overwrites'
echo "noctalia config tests passed"
