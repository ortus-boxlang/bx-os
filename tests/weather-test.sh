#!/usr/bin/env bash
# `bxrig weather ...`, `bxrig time in PLACE`, world clock places, `time zone PLACE`, with a fake curl (place search, forecast, ipwho.is), timedatectl and sudo.
# Usage: weather-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/fake"; export LOG="$tmp/log"; : > "$LOG"
echo UTC > "$tmp/fake/zone"
cat > "$tmp/bin/curl" <<'F'
#!/usr/bin/env bash
echo "curl $*" >> "$LOG"
[[ -n "${OFFLINE:-}" ]] && exit 7
url="${@: -1}"; name=""; lat=""
for a in "$@"; do case "$a" in name=*) name="${a#name=}" ;; latitude=*) lat="${a#latitude=}" ;; esac; done
case "$url" in
  *geocoding-api*)
    case "$(echo "$name" | tr 'A-Z' 'a-z')" in
      "ciudad de mexico") echo '{"results":[{"id":1,"name":"Ciudad de México","latitude":19.42847,"longitude":-99.12766,"country_code":"MX","timezone":"America/Mexico_City","country":"México","admin1":"Ciudad de México"}]}' ;;
      sydney) echo '{"results":[{"id":2,"name":"Sydney","latitude":-33.86785,"longitude":151.20732,"country_code":"AU","timezone":"Australia/Sydney","country":"Australia","admin1":"New South Wales"},{"id":3,"name":"Sydney","latitude":46.14,"longitude":-60.19,"country_code":"CA","timezone":"America/Glace_Bay","country":"Canada","admin1":"Nova Scotia"}]}' ;;
      madrid) echo '{"results":[{"id":4,"name":"Madrid","latitude":40.4165,"longitude":-3.70256,"country_code":"ES","timezone":"Europe/Madrid","country":"España","admin1":"Comunidad de Madrid"}]}' ;;
      *) echo '{"generationtime_ms":0.3}' ;;
    esac ;;
  *api.open-meteo.com*)
    echo '{"current":{"temperature_2m":6.3,"apparent_temperature":4.8,"weather_code":61,"wind_speed_10m":10.0,"relative_humidity_2m":71,"surface_pressure":1013.0,"is_day":1},"daily":{"temperature_2m_max":[18.8],"temperature_2m_min":[5.9]}}' ;;
  *ipwho.is*)
    echo '{"success":true,"city":"Madrid","region":"Madrid","country":"Spain","country_code":"ES","latitude":40.41,"longitude":-3.7,"timezone":{"id":"Europe/Madrid"}}' ;;
  *) exit 22 ;;
esac
F
cat > "$tmp/bin/timedatectl" <<'F'
#!/usr/bin/env bash
echo "timedatectl $*" >> "$LOG"
case "$1" in
  show) printf 'Timezone=%s\nNTP=yes\nNTPSynchronized=yes\nLocalRTC=no\n' "$(cat "$FAKE/zone")" ;;
  list-timezones) printf 'UTC\nEurope/Madrid\nAmerica/New_York\n' ;;
  set-timezone) echo "$2" > "$FAKE/zone" ;;
esac
exit 0
F
printf '#!/usr/bin/env bash\necho "systemctl $*" >> "$LOG"\n[[ "$1" == is-active ]] && exit 3\nexit 0\n' > "$tmp/bin/systemctl"
stub_sudo_log
stub_id
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" USER=dev FAKE="$tmp/fake" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_CACHE_HOME="$tmp/cache" BXRIG_STATE_HOME="$tmp/state" LANG="${LANG_UNDER_TEST:-es_MX.UTF-8}" PATH="$tmp/bin:$PATH" OFFLINE="${OFFLINE:-}" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
forecasts() { grep -c '/v1/forecast' "$LOG" || true; }

# ---- weather in a place typed in your language ----
run "$binary" weather in Ciudad de Mexico --json | jq -e '.data.place.name == "Ciudad de México" and .data.weather.temp == 6 and .data.weather.unit == "C" and .data.weather.text == "Light rain" and .data.weather.high == 19 and .data.weather.low == 6 and .data.weather.glyph == "cloud-rain"' >/dev/null || fail 'weather in a place: name, Celsius for a Mexican locale, words, glyph'
has 'name=Ciudad de Mexico' && has 'language=es' || fail 'the place goes to the search as typed, with the language of the locale'
n="$(forecasts)"; run "$binary" weather en Ciudad de Mexico >/dev/null
[[ "$(forecasts)" == "$n" ]] || fail 'a second reading within 15 minutes comes from the cache'
LANG_UNDER_TEST=en_US.UTF-8 run "$binary" weather Ciudad de Mexico --json | jq -e '.data.weather.unit == "F" and .data.weather.temp == 43 and .data.weather.wind_unit == "mph"' >/dev/null || fail 'a US locale reads Fahrenheit and mph from the same cache'
run "$binary" weather Ciudad de Mexico | grep -q 'Ciudad de México, México: 6°C, Light rain' || fail 'the text line'
[[ "$(code "$binary" weather Atlantis)" == 4 ]] || fail 'an unknown place exits 4'
[[ "$(code "$binary" weather)" == 4 ]] || fail 'no place and none set exits 4'
run "$binary" weather Sydney --json | jq -e '(.data.others | length) == 2 and .data.place.country_code == "AU"' >/dev/null || fail 'the first match is used and the others are listed'

# ---- your place and units ----
[[ "$(code "$binary" weather place Madrid)" == 2 ]] || fail 'setting your place without --yes is a plan'
run "$binary" weather place Madrid --yes >/dev/null; jq -e '.place.name == "Madrid" and .place.timezone == "Europe/Madrid"' "$tmp/cfg/bxrig/weather.json" >/dev/null || fail 'the place is saved'
run "$binary" weather --json | jq -e '.data.place.name == "Madrid"' >/dev/null || fail 'no words means your place'
# ---- no network: the last reading of your place, marked (a typed place needs the search, so it needs the network) ----
for f in "$tmp"/cache/weather/*.json; do jq '.fetched = 0' "$f" > "$f.t" && mv "$f.t" "$f"; done
OFFLINE=1 run "$binary" weather --json | jq -e '.data.stale == true and .data.weather.temp == 6' >/dev/null || fail 'offline shows the last reading of your place as stale'
[[ "$(OFFLINE=1 code "$binary" weather Ciudad de Mexico)" == 4 || "$(OFFLINE=1 code "$binary" weather Ciudad de Mexico)" == 6 ]] || fail 'offline a typed place cannot be found'
: > "$LOG"; [[ "$(code "$binary" weather place auto)" == 2 ]] && ! has 'ipwho.is' || fail 'auto without --yes asks nothing of the network'
run "$binary" weather place auto --yes >/dev/null; has 'ipwho.is' && jq -e '.place.country_code == "ES"' "$tmp/cfg/bxrig/weather.json" >/dev/null || fail 'auto guesses the place from the IP address, only with --yes'
run "$binary" weather units f --yes >/dev/null; run "$binary" weather --json | jq -e '.data.weather.unit == "F"' >/dev/null || fail 'units f'
[[ "$(code "$binary" weather units kelvin --yes)" == 2 ]] || fail 'bad units exit 2'

# ---- the time there ----
run "$binary" time in Sydney --json | jq -e '.data.place.timezone == "Australia/Sydney" and (.data.time | test("^[0-9]{2}:[0-9]{2}$")) and (.data.offset | test("h$")) and .data.weather.text == "Light rain"' >/dev/null || fail 'time in a place: zone, time, offset, weather'
[[ "$(code "$binary" time in)" == 2 ]] || fail 'time in without a place exits 2'

# ---- no worldclock.json yet: the weather uses the same default zones as time world ----
rm -f "$tmp/cfg/bxrig/worldclock.json"
run "$binary" weather world --json | jq -e '(.data.zones | length) == 4' >/dev/null || fail 'weather world falls back to the default world clock zones'

# ---- the world clock by place ----
run "$binary" time world add Ciudad de Mexico --yes >/dev/null
jq -e '(.zones | index("America/Mexico_City")) != null and .places["America/Mexico_City"].name == "Ciudad de México"' "$tmp/cfg/bxrig/worldclock.json" >/dev/null || fail 'a place added to the world clock is saved with its zone and coordinates'
run "$binary" time world --json | jq -e '[.data.zones[] | select(.tz == "America/Mexico_City")][0].label == "Ciudad de México"' >/dev/null || fail 'the world clock shows the place name in your language'
run "$binary" weather world --json | jq -e '([.data.zones[] | select(.tz == "America/Mexico_City")][0].weather.temp != null) and .data.here.place.name != null' >/dev/null || fail 'weather world: your place and every zone'
run "$binary" time world remove Ciudad de Mexico --yes >/dev/null; ! jq -e '.zones | index("America/Mexico_City")' "$tmp/cfg/bxrig/worldclock.json" >/dev/null || fail 'remove by place name'
[[ "$(code "$binary" time world add Atlantis --yes)" == 4 ]] || fail 'an unknown place exits 4'
run "$binary" time world add Europe/Madrid --yes >/dev/null; jq -e '.zones | index("Europe/Madrid")' "$tmp/cfg/bxrig/worldclock.json" >/dev/null || fail 'a plain zone still works'

# ---- this computer's zone by place ----
[[ "$(code "$binary" time zone Madrid)" == 2 ]] || fail 'time zone by place is a plan without --yes'
run "$binary" time zone Madrid --yes >/dev/null; [[ "$(cat "$tmp/fake/zone")" == Europe/Madrid ]] || fail 'time zone Madrid sets Europe/Madrid'
# ---- the zone nearest to a point of the map ----
run "$binary" time near @40.4,-3.7 --json | jq -e '.data.zone == "Europe/Madrid" and (.data.time | test("^[0-9]{2}:[0-9]{2}$"))' >/dev/null || fail 'time near Madrid'
run "$binary" time near @-33.9,151.2 --json | jq -e '.data.zone == "Australia/Sydney"' >/dev/null || fail 'time near Sydney'
[[ "$(code "$binary" time near 40)" == 2 && "$(code "$binary" time near x,y)" == 2 ]] || fail 'time near needs two numbers'

# ---- the bar clock has no weather setting (weather stays in the cities and Dense's Noctalia widget) ----
run "$binary" appearance bar layout standard >/dev/null; grep -q '^\[plugin_settings."bxrig/clock"\]' "$tmp/cfg/noctalia/config.toml" || fail 'the Clock plugin settings were not rendered'
! grep -q '^weather = ' "$tmp/cfg/noctalia/config.toml" || fail 'the Clock plugin has no weather-in-bar setting'

# ---- saved places, wind and pressure units ----
run "$binary" weather place list --json | jq -e '.data.saved == []' >/dev/null || fail 'no saved places at first'
[[ "$(code "$binary" weather place add Sydney)" == 2 ]] || fail 'add without --yes is a plan'
run "$binary" weather place add Sydney --yes >/dev/null; run "$binary" weather place add Sydney --yes >/dev/null; run "$binary" weather place add Madrid --yes >/dev/null
run "$binary" weather place list --json | jq -e '(.data.saved | length) == 2 and .data.saved[0].country_code == "AU"' >/dev/null || fail 'two places saved, a duplicate is not added twice'
jq -e '.place.name == "Madrid" and (.saved | length) == 2' "$tmp/cfg/bxrig/weather.json" >/dev/null || fail 'saving a place keeps your current place'
run "$binary" weather place use sydney --yes --json | jq -e '.data.place.country_code == "AU"' >/dev/null || fail 'use sets the current place by part of its name'
run "$binary" weather place use 2 --yes --json | jq -e '.data.place.name == "Madrid"' >/dev/null || fail 'use takes a number from the list'
[[ "$(code "$binary" weather place use Atlantis --yes)" == 4 ]] || fail 'an unknown saved place exits 4'
run "$binary" weather place remove 1 --yes --json | jq -e '(.data.saved | length) == 1 and .data.removed.country_code == "AU"' >/dev/null || fail 'remove drops it'
run "$binary" weather units wind ms --yes >/dev/null; run "$binary" weather units pressure inhg --yes >/dev/null
run "$binary" weather --json | jq -e '.data.weather.wind_unit == "m/s" and .data.weather.wind == 3 and .data.weather.pressure_unit == "inHg" and .data.weather.pressure == 29.91' >/dev/null || fail 'wind 10 km/h is 3 m/s, 1013 hPa is 29.91 inHg'
run "$binary" weather units --json | jq -e '.data.wind == "ms" and .data.pressure == "inhg"' >/dev/null || fail 'units shows wind and pressure'
[[ "$(code "$binary" weather units wind furlongs --yes)" == 2 ]] || fail 'a bad wind unit exits 2'
run "$binary" weather units pressure mmhg --yes >/dev/null; run "$binary" weather --json | jq -e '.data.weather.pressure == 760' >/dev/null || fail 'mmHg'
jq -e '.place.name == "Madrid" and (.saved | length) == 1' "$tmp/cfg/bxrig/weather.json" >/dev/null || fail 'changing units keeps the places'
echo "weather-test ok"
