#!/usr/bin/env bash
# The Noctalia adapter of the plugins, without Noctalia: it draws every element the interface offers, and its connection loop keeps the order,
# comes back after a restart of the service, cleans up and ends with the shell. Skipped without boxlang, nc or python3.
# Usage: plugin-adapter-test.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
for need in boxlang python3 nc; do command -v "$need" >/dev/null || { echo "plugin-adapter-test skipped (needs $need)"; exit 0; }; done
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/classes" "$tmp/run/bxos" "$tmp/config"
printf %s "{\"sources\":{\"hyprland\":false,\"udev\":false,\"files\":false,\"dbus\":false,\"cache\":false}}" > "$tmp/config/events.json"
cp -r "$root"/src/resources/templates/events/. "$tmp/classes/"
cp "$root/tests/lib/channels-service.bxs" "$tmp/classes/service.bxs"
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
PYTHONPATH="$root/tests/lib" python3 "$root/tests/plugin_adapter_test.py" "$root" "$tmp"
echo "plugin-adapter-test ok"
