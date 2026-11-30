---
title: Clock, weather and time zones
order: 11
summary: The Clock panel with weather per zone, the clock format, this computer's time zone, a day and night map, and the weather next to the bar clock. Every place is typed in your own language.
---

# Clock, weather and time zones

Click the clock in the bar (or press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>W</kbd>) to open the Clock panel. It has five pages.

| Page | What it does |
|---|---|
| **Clocks** | Every zone you follow: date, time, offset from you, a day bar, and its weather. |
| **Format** | Hours (24 or 12), date style, seconds, temperature units and weather in the bar. |
| **Zone** | This computer's time zone, the automatic zone switch, and a place search. |
| **Map** | A dot map of the world with day and night, and your zones marked. |
| **Reminders** | The reminders page, unchanged. |

![Clocks with the weather of each zone](../assets/screenshots/clock-weather-clocks.webp)

![Format](../assets/screenshots/clock-weather-format.webp)

![The map](../assets/screenshots/clock-weather-map.webp)

## Places in your own words

Type a place the way you say it. The place search (Open-Meteo, no key) finds it in any language and answers in the language of your system:

```bash
bxrig weather in Mexico City
bxrig weather en Tokio
bxrig time in Sydney
bxrig time world add "Ciudad de México" --yes
bxrig time zone Madrid --yes
```

The first match is used and the others are listed. Only the coordinates go to the weather service. A reading is kept for 15 minutes and, with no network, the last one is shown and marked as stale. The words of a weather code ("Light rain") are English for now.

Your own place and units are in `~/.config/bxrig/weather.json`:

```bash
bxrig weather place Madrid --yes     # set it by name
bxrig weather place auto --yes       # guess it from your IP address (ipwho.is sees the address; asked first)
bxrig weather units auto|c|f --yes   # auto: Fahrenheit for US, LR, MM, BS, BZ, KY and PW locales
```

## Weather in the bar

Off by default. Turn it on in the Format page or with the command:

```bash
bxrig time bar weather off|icon|temp|both --yes
```

![The bar clock with the weather](../assets/screenshots/clock-weather-bar.webp)

The Dense bar layout also has Noctalia's own weather widget; this option is separate and does not need it.

## This computer's zone

The Zone page shows the zone and has the automatic switch (`bxrig time auto on|off`) and a place search with three buttons: **Follow** (add to the world clock), **My place** (your weather place) and **Set zone** (this computer). Setting the machine zone and the automatic switch need `sudo`, so they open in a terminal.

## Limits

- Typing in the panel's search field was not verified in the test desktop (the key presses did not reach it), so the search was checked through the command and the results card with a preset text.
- The Map is a stylized dot picture. It marks your zones and shows day and night, but a click on it does nothing yet.
- Not tried on a real laptop with a changing location or on Plasma.
