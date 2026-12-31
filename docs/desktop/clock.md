---
title: Clock, weather and time zones
order: 11
summary: The Date and time panel with weather per zone, the clock format, this computer's time zone, a day and night map, and reminders. Every place is typed in your own language.
---

# Clock, weather and time zones

Click the clock in the bar (or press <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>W</kbd>) to open the Date and time panel. It has four tabs. **Detach** at the top right turns it into a bigger window that stays open; **Dock** puts it back.

| Tab | What it does |
|---|---|
| **Overview** | The time, up to five world clocks, the month and today's agenda. |
| **Time zones** | A dot map of the world with day and night, a card per zone with its time, offset, day bar and weather, a box to add a city, and this computer's zone, automatic zone and network time. |
| **Format** | Hours (24 or 12), date style, seconds, language and temperature units for the cities. |
| **Reminders** | Add a reminder for a time, mark it done, remove it, or clear them all. See [Calendar and reminders](../data/calendar.md). |

`noctalia msg panel-open bxos/connect:datetime zones` opens it on a tab (`overview`, `zones`, `format`, `reminders`).

![Clocks with the weather of each zone](../../assets/screenshots/clock-weather-clocks.webp)

![Format](../../assets/screenshots/clock-weather-format.webp)

![The map](../../assets/screenshots/clock-weather-map.webp)

## Places in your own words

Type a place the way you say it. The place search (Open-Meteo, no key) finds it in any language and answers in the language of your system:

```bash
bxos weather in Mexico City
bxos weather en Tokio
bxos time in Sydney
bxos time world add "Ciudad de México" --yes
bxos time zone Madrid --yes
```

The first match is used and the others are listed. Only the coordinates go to the weather service. A reading is kept for 15 minutes and, with no network, the last one is shown and marked as stale. The words of a weather code ("Light rain") are English for now.

Your own place and units are in `~/.config/bxos/weather.json`:

```bash
bxos weather place Madrid --yes     # set it by name
bxos weather place auto --yes       # guess it from your IP address (ipwho.is sees the address; asked first)
bxos weather units auto|c|f --yes   # auto: Fahrenheit for US, LR, MM, BS, BZ, KY and PW locales
```

## Weather on the bar

The bar clock shows only the date and time. Weather stays in the zone cards on the Time zones tab; the temperature units above control how those readings are shown. The Dense bar layout also has Noctalia's own weather widget in the middle of the bar, next to the island, with its panel in the control center.

## This computer's zone

The Time zones tab shows this computer's zone with the automatic switch (`bxos time auto on|off`) and network time (`bxos time ntp on|off`). Type a city in the box and press **Add** to follow it. Changing the machine zone and the two switches need admin rights, so the panel asks for your password first. Your own weather place is set with `bxos weather place PLACE`.

## The setup wizard

The setup wizards no longer ask for the world clock or the weather. Set your city (typed in your language, or `auto` to find it from your IP address, which a location service sees) with `bxos weather place`, and the zones with `bxos time world`, as above.

## The map

The map on the Time zones tab shades the night side and marks your zones (this computer in the accent color). `bxos time near @LAT,LON` finds the zone nearest to a point.

## Limits

- Typing in the panel's search field was not verified in the test desktop (the key presses did not reach it, and a stray dialog was holding the keyboard). The panels now ask for the keyboard on click (`keyboard_focus = "on_demand"`). The search itself is tested through the command, and the results card was seen with a preset text.
- The Map is a stylized dot picture; a dot picks the nearest zone, not a city.
- Not tried on a real laptop with a changing location.
