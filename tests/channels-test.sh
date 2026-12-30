#!/usr/bin/env bash
# The channels of the event bus (bxos.channels): many named channels over one connection, messages checked, order kept, queues with several workers,
# slow jobs interrupted and long lines cut in parts. Runs the packed classes on BoxLang with a few test handlers. Skipped without boxlang or python3.
# Usage: channels-test.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
for need in boxlang python3; do command -v "$need" >/dev/null || { echo "channels-test skipped (needs $need)"; exit 0; }; done
tmp="$(mktemp -d)"; pid=""
trap '[[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true; rm -rf "${tmp:?}"' EXIT
cp -r "$root"/src/resources/templates/events/. "$tmp/"
mkdir -p "$tmp/config" "$tmp/run"
echo '{"sources":{"hyprland":false,"udev":false,"files":false,"dbus":false,"cache":false}}' > "$tmp/config/events.json"
cp "$root/tests/lib/channels-service.bxs" "$tmp/service.bxs"
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
( cd "$tmp" && exec env FOLDER="$tmp" boxlang service.bxs ) > "$tmp/log" 2>&1 & pid=$!
for _ in $(seq 1 100); do grep -q '^ready' "$tmp/log" && break; sleep 0.2; done
grep -q '^ready' "$tmp/log" || { echo "FAIL: the bus did not start"; head -20 "$tmp/log"; exit 1; }
PYTHONPATH="$root/tests/lib" python3 "$root/tests/channels_test.py" "$tmp/run/events.sock" || { head -20 "$tmp/log"; exit 1; }
echo "channels-test ok"
