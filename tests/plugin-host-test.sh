#!/usr/bin/env bash
# The plugins (bxos.manager and, in their sandboxes, bxos.plugins): loading by folder, injection, state, clicks, events, queues, settings, storage,
# permissions, what a plugin cannot reach, one that misbehaves or crashes, and reload on save. Uses tests/lib/plugins/weather and plugins the test writes. Skipped without boxlang, MatchBox, bubblewrap or python3.
# Usage: plugin-host-test.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
for need in boxlang matchbox bwrap python3; do command -v "$need" >/dev/null || { echo "plugin-host-test skipped (needs $need)"; exit 0; }; done
tmp="$(mktemp -d)"; pid=""
trap '[[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true; rm -rf "${tmp:?}"' EXIT
cp -r "$root"/src/resources/templates/events/. "$tmp/"
mkdir -p "$tmp/config" "$tmp/run" "$tmp/state" "$tmp/bin" "$tmp/installed"
echo '{"sources":{"hyprland":false,"udev":false,"files":false,"dbus":false,"cache":false}}' > "$tmp/config/events.json"
cp -r "$root/tests/lib/plugins/weather" "$tmp/installed/"
cp "$root/tests/lib/plugins-service.bxs" "$tmp/service.bxs"
# what a plugin and the host call: each writes down how it was called
for name in notify-send noctalia systemctl; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$name" "$tmp" > "$tmp/bin/$name"; done
# the question about the program is answered with Allow, every other one is closed
printf 'case "$*" in *--action*"the program echo"*) echo allow ;; esac\n' >> "$tmp/bin/notify-send"
printf '#!/bin/sh\n[ "$1" != plugins ] || { echo "bxos $*" >> "%s/calls"; exit 0; }\n' "$tmp" > "$tmp/bin/bxos"
printf '[ "$3" = PLUGIN_WEATHER_KEY ] && echo "{\\"data\\":{\\"value\\":\\"s3cret\\"}}" || exit 4\n' >> "$tmp/bin/bxos"
chmod +x "$tmp"/bin/*
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
export HOME="$tmp" FOLDER="$tmp" PATH="$tmp/bin:$PATH" PYTHONPATH="$root/tests/lib"
python3 "$root/tests/plugin_host_test.py" prepare
# a website with https:// that only this service trusts
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$tmp/site.key" -out "$tmp/site.pem" 2>/dev/null
keytool -importcert -noprompt -alias site -file "$tmp/site.pem" -keystore "$tmp/trusted.p12" -storetype PKCS12 -storepass changeit 2>/dev/null
( cd "$tmp" && export LC_ALL=es_MX.UTF-8 JDK_JAVA_OPTIONS="-Djavax.net.ssl.trustStore=$tmp/trusted.p12 -Djavax.net.ssl.trustStorePassword=changeit"; exec boxlang service.bxs ) > "$tmp/log" 2>&1 & pid=$!
for _ in $(seq 1 100); do grep -q '^ready' "$tmp/log" && break; sleep 0.2; done
python3 "$root/tests/plugin_host_test.py" run || { head -20 "$tmp/log"; tail -30 "$tmp/bxos.log"; exit 1; }
echo "plugin-host-test ok"
