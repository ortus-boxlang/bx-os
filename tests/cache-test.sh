#!/usr/bin/env bash
# `bxrig cache status|get|warm|clear|invalidate|verify`: caches follow their source files. Usage: cache-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home/.local/share/applications"
export BXRIG_SELF="$binary"
run() { env HOME="$tmp/home" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_STATE_HOME="$tmp/state" BXRIG_CACHE_HOME="$tmp/cache" "$@"; }

run "$binary" cache --json | jq -e '.ok and (.data.caches | length == 7) and (.data.caches | all(.state == "missing"))' >/dev/null || fail 'nothing is cached at first'
[[ "$(code "$binary" cache get nope)" == 4 ]] || fail 'unknown cache exits 4'
[[ "$(code "$binary" cache get)" == 2 ]] || fail 'get needs a name'

# get builds on a miss and answers from the cache after
run "$binary" cache get apps --json | jq -e '.data.apps | type == "array"' >/dev/null || fail 'first get builds, and gives the data as the command prints it'
built="$(stat -c %Y "$tmp/cache/store/apps.json")"; sleep 1.1
run "$binary" cache get apps --json >/dev/null; [[ "$(stat -c %Y "$tmp/cache/store/apps.json")" == "$built" ]] || fail 'second get is a hit (the file is not written again)'
run "$binary" cache get apps --refresh --json >/dev/null; [[ "$(stat -c %Y "$tmp/cache/store/apps.json")" != "$built" ]] || fail '--refresh rebuilds'
[[ -s "$tmp/cache/store/apps.json" ]] || fail 'the cache file is in the store folder'

# a new app changes the signature: the cache is stale and the next get rebuilds
run "$binary" cache --json | jq -e '.data.caches[] | select(.name == "apps") | .state == "fresh"' >/dev/null || fail 'apps fresh'
printf '[Desktop Entry]\nType=Application\nName=Cache Probe\nExec=true\n' > "$tmp/home/.local/share/applications/cache-probe.desktop"
run "$binary" cache --json | jq -e '.data.caches[] | select(.name == "apps") | .state == "stale"' >/dev/null || fail 'a new app makes the apps cache stale'
run "$binary" cache get apps --json | jq -e '[.data.apps[].name] | index("Cache Probe") != null' >/dev/null || fail 'the rebuilt cache has the new app'

# a settings change shows too
run "$binary" cache get settings --json >/dev/null
run "$binary" appearance island set peek-seconds 9 >/dev/null
run "$binary" cache --json | jq -e '.data.caches[] | select(.name == "settings") | .state == "stale"' >/dev/null || fail 'a changed settings file makes settings stale'

# warm builds the rest and keeps the fresh ones; weather has no place here and says so
run "$binary" cache warm --json > "$tmp/w.json" || true
jq -e '(.data.fresh | index("apps") != null) and (.data.built | index("themes") != null) and (.data.failed | map(.name) == ["weather"])' "$tmp/w.json" >/dev/null || fail "warm: $(cat "$tmp/w.json")"
[[ "$(code "$binary" cache warm)" == 6 ]] || fail 'warm exits 6 when a cache could not be built'
run "$binary" cache warm themes layouts --json | jq -e '.ok' >/dev/null || fail 'warm by name'

# the folders the event bus watches: the .desktop folders, and the settings files through their folder
run "$binary" cache paths --json | jq -e '(.data.watch | map(select(.names | index("*.desktop"))) | length >= 1) and (.data.watch | map(select(.names | index("island.json"))) | length == 1)' >/dev/null || fail 'cache paths'

# verify drops what no longer matches; clear and invalidate drop on request and never touch wallpapers
rm "$tmp/home/.local/share/applications/cache-probe.desktop"
run "$binary" cache verify --json | jq -e '.data.dropped | index("apps") != null' >/dev/null || fail 'verify drops the stale cache'
run "$binary" cache invalidate themes --json | jq -e '.data.cleared == ["themes"]' >/dev/null || fail 'invalidate'
mkdir -p "$tmp/home/.local/share/bxrig/wallpapers"; : > "$tmp/home/.local/share/bxrig/wallpapers/keep.webp"
run "$binary" cache clear --json | jq -e '.ok' >/dev/null || fail 'clear'
run "$binary" cache --json | jq -e '.data.caches | all(.state == "missing")' >/dev/null || fail 'everything cleared'
[[ -e "$tmp/home/.local/share/bxrig/wallpapers/keep.webp" ]] || fail 'clear touched the wallpapers'
echo "cache tests passed"
