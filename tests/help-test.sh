#!/usr/bin/env bash
# `bxos help` and `bxos help COMMAND`: the list, one command, JSON, unknown. Usage: help-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
root="$(cd "$(dirname "$binary")/.." && pwd)"
out="$("$binary" help)"
for g in "START HERE" "INSTALL AND REMOVE" "DESKTOP SETUP" "LOOK AND FEEL" "SYSTEM AND SECURITY" "DEVELOP" "EVERYDAY TOOLS"; do grep -q "^  $g\$" <<<"$out" || fail "the list has no group: $g"; done
grep -q '^    appearance ' <<<"$out" && grep -q '^    time ' <<<"$out" && grep -q '^    security ' <<<"$out" || fail 'new commands are listed'
# bare `bxos` shows the same list
[[ "$("$binary")" == "$out" ]] || fail 'no command shows the help'
# every top level command class is in the list (the generator checks it too)
for r in $(grep -E '^// command: [a-z0-9-]+$' "$root/src/bxos/CommandIndex.bx" | sed 's/^\/\/ command: //' | sort -u); do grep -q "^    $r " <<<"$out" || fail "the help does not list: $r"; done
one="$("$binary" help time)"
grep -q '^bxos time ' <<<"$one" && grep -q '^    bxos time zone' <<<"$one" && grep -q 'bxos time sync --yes' <<<"$one" || fail "help time: $one"
grep -q 'Changes the system: needs --yes' <<<"$one" || fail 'help says when --yes is needed'
! grep -q 'Changes the system' <<<"$("$binary" help appearance)" || fail 'appearance acts at once, so it does not claim to need --yes'
"$binary" help time --json | jq -e '.ok and .data.command.name == "time" and (.data.command.examples | length > 0)' >/dev/null || fail 'help --json'
"$binary" help --json | jq -e '(.data.groups | length == 7) and ([.data.groups[].commands[]] | length >= 80)' >/dev/null || fail 'help list --json'
set +e; "$binary" help nonsense >/dev/null 2>&1; c=$?; set -e; [[ $c == 2 ]] || fail "unknown command exits 2 (got $c)"
# every command line in the list is one short line (the brief)
awk '/^    [a-z]/ { if (length($0) > 90) bad = bad $1 " " } END { exit bad != "" }' <<<"$out" || fail 'a list line is too long'
# a command with many forms prints one per line, never one long wrapped line
[[ "$("$binary" ai | head -1)" == 'Usage:' ]] || fail 'bxos ai prints its forms one per line'
[[ "$("$binary" ai | wc -l)" -gt 10 ]] || fail 'bxos ai lists many forms'
# --version and --help work at the top and on every command
[[ "$("$binary" --version)" == bxos\ * ]] || fail '--version prints "bxos VERSION"'
[[ "$("$binary" -v)" == "$("$binary" --version)" ]] || fail '-v is --version'
"$binary" --version --json | jq -e '.data.version != "" and .exit == 0' >/dev/null || fail '--version --json'
"$binary" --help | grep -q 'bxos COMMAND --help' || fail '--help lists the commands'
[[ "$("$binary" -h)" == "$("$binary" --help)" ]] || fail '-h is --help'
for name in $(jq -r '.groups[].commands[].name' "$root/website/docs/reference/cli.json"); do
	out="$("$binary" "$name" --help 2>&1)" || fail "$name --help exits 0"
	grep -q "^bxos $name " <<<"$out" || fail "$name --help shows the command's page"
	[[ "$("$binary" "$name" -h 2>&1)" == "$out" ]] || fail "$name -h is $name --help"
done
set +e; "$binary" nonsense --help >/dev/null 2>&1; c=$?; set -e; [[ $c == 2 ]] || fail "an unknown command with --help exits 2 (got $c)"
# flags that no code reads are not listed, so they are a usage error (exit 2), not silently ignored
for pair in "time --demo" "init --bucket" "timemachine --host" "profile-list --shell" "toolchain --keys"; do
	set +e; "$binary" ${pair%% *} ${pair#* } >/dev/null 2>&1; c=$?; set -e
	[[ $c == 2 ]] || fail "$pair is rejected as an unknown option (got $c)"
done
# every flag in cli.json has a description of at most 70 characters
jq -e '[.groups[].commands[].flags[]? | select((.desc // "") == "" or (.desc | length) > 70)] | length == 0' "$root/website/docs/reference/cli.json" >/dev/null || fail 'a flag has no description or one that is too long'
# the docs page and the embedded data are current
bash "$root/bootstrap/gen-docs.sh" --check >/dev/null || fail 'website/docs/reference/commands.md or CommandFlagData.bx is stale'
echo "help-test: ok"
