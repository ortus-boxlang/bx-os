---
name: bxos-power-panel
description: Work on BxOS power status, battery health, charging thresholds, history, automation, and the Noctalia Power panel.
---

# BxOS Power Panel

## Existing ownership

- BoxLang backend: `src/bxos/Power.bx`.
- Noctalia UI: `src/resources/templates/noctalia-plugins/power/panel.luau`.
- Manifest: `src/resources/templates/noctalia-plugins/power/plugin.toml`.
- Power data comes from `/sys/class/power_supply`, `powerprofilesctl`, `upower`, logind, swap, and kernel resume state.
- The panel should own battery/power management, not logout, restart, shutdown, or general session actions.

## Data rules

- Support multiple `BAT*` devices; do not silently assume the first battery is the only one in new UI.
- Report AC/USB sources separately, including online state and wattage when available.
- Clamp health percentages to 0–100. Treat unsupported or zero threshold values as unavailable.
- Keep charge-start and charge-end threshold support capability-dependent; never show a misleading control when the kernel attribute is absent.
- Root-required operations such as lid policy and charge thresholds go through `store.admin` (the centered administrator prompt, `bxos admin run`), never a terminal. See `bxos-connect-plugin`. The power panel now lives in `src/resources/templates/noctalia-plugins/connect/power.luau`.

## Panel structure

Keep the panel tabbed:

- **Overview:** charge, profile, lid actions, suspend/hibernate.
- **Details:** AC source, battery health, cycles, voltage/capacity, and thresholds.
- **History:** power/battery graph, retention, clear, CSV/JSON export.
- **Automation:** low-battery thresholds, profile selection, critical action, enable/disable.

The Power panel must not link back to Noctalia's duplicate Power tab. Hide that Noctalia tab in generated config with `control_center.hidden_tabs`.

## History and automation

- Persist history under BxOS state, retain a bounded period and sample count, and expose an explicit force/clear operation.
- Automation settings belong in BxOS config/state, not in transient Lua variables.
- When enabled, use a user systemd service/timer; automation must still be safe when no battery is present or AC power is connected.
- Add cooldown/debounce state so low-battery notifications and suspend actions do not repeat every timer tick.

## Testing

- Test `Power.bx` with fake power-supply files and fake commands.
- Test panel structure with `tests/plugin_quick_power_test.bxs`.
- Test both supported and unavailable hardware paths: no battery, no charge thresholds, missing hibernate resume, multiple batteries, and AC connected.
