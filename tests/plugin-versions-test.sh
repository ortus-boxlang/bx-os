#!/usr/bin/env bash
# The versions of a plugin: git tags, release notes from a fake GitHub, one version newer or older, staying on a version, and what is not offered.
# The plugin stays off, so this needs no service. Skipped without git or jq. Usage: plugin-versions-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
for need in git jq; do command -v "$need" >/dev/null || { echo "plugin-versions-test skipped (needs $need)"; exit 0; }; done
mkdir -p "$tmp/home" "$tmp/bin" "$tmp/run" "$tmp/repositories/owner"
export CALLS="$tmp/calls" ANSWER="$tmp/releases.json"; : > "$CALLS"
stub noctalia 'echo "noctalia $*" >> "$CALLS"'
# the second page of releases is $ANSWER.2
stub curl 'echo "curl $*" >> "$CALLS"; file="$ANSWER"; address="${!#}"; [[ "$address" != *"&page="* ]] || file="$ANSWER.${address##*&page=}"; [[ -f "$file" ]] || exit 22; cat "$file"'
# git finds github.com/owner in a folder here
run() { env HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/cfg" XDG_DATA_HOME="$tmp/data" BXOS_DATA_HOME="$tmp/data/bxos" XDG_STATE_HOME="$tmp/state" BXOS_SELF="$binary" XDG_RUNTIME_DIR="$tmp/run" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.$tmp/repositories/.insteadOf" GIT_CONFIG_VALUE_0="https://github.com/" PATH="$tmp/bin:$PATH" "$@"; }
plugins() { run "$binary" plugins "$@"; }
# json 'jq test' 'what is checked' ARGUMENTS
json() { local test="$1" what="$2"; shift 2; local answer; answer="$(plugins "$@" --json || true)"; jq -e "$test" >/dev/null <<<"$answer" || fail "$what: $(head -c 1800 <<<"$answer")"; }
gives() { local wanted="$1" what="$2"; shift 2; local got=0; plugins "$@" >/dev/null 2>&1 || got=$?; [[ "$got" == "$wanted" ]] || fail "$what: exit $got, wanted $wanted. Again: $(plugins "$@" 2>&1 | head -c 900)"; }
says() { local wanted="$1" what="$2"; shift 2; local text; text="$(plugins "$@" || true)"; [[ "$text" == *"$wanted"* ]] || fail "$what: $text"; }
git_() { git -C "$source" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
# release VERSION TAG: a commit with that version, and its tag when one is given
release() { jq --arg v "$1" '.version = $v' "$source/plugin.json" > "$tmp/new.json"; mv "$tmp/new.json" "$source/plugin.json"; echo "version $1" > "$source/NOTES.md"; git_ add -A; git_ commit -qm "$1"; [[ -z "${2:-}" ]] || git_ tag ${3:-} "$2"; }
fresh() { rm -rf "${tmp:?}/state/bxos/plugins/releases"; }
registry="$tmp/cfg/bxos/plugins.json"; installed="$tmp/data/bxos/plugins/weather"

source="$tmp/repositories/owner/rates"; cp -r "$root/tests/lib/plugins/weather" "$source"; git -C "$source" init -q
release 1.0.0 v1.0.0
release 1.1.0 1.1.0 '-a -m message'
release 1.2.0 v1.2.0
release 2.0.0-beta.1 v2.0.0-beta.1
git_ tag not-a-version; git_ tag v3; git_ branch v1.1.0
release 9.9.9 # not marked: nobody gets it
cat > "$ANSWER" <<'J'
[{"tag_name":"v2.0.0-beta.1","published_at":"2026-12-30T08:00:00Z","prerelease":true,"draft":false,"body":""},
 {"tag_name":"v1.2.0","published_at":"2026-11-14T08:00:00Z","prerelease":false,"draft":false,"body":"## Highlights\r\n<!-- hidden -->\r\n- A **chart** of the [last days](https://x.example)\r\n- Fixed \u001b[31mred\u202e text\r\n![picture](https://x.example/a.png)\r\n\r\n---\r\n"},
 {"tag_name":"1.1.0","published_at":"2026-10-02T08:00:00Z","prerelease":false,"draft":false,"body":"* Second"},
 {"tag_name":"v7.0.0","published_at":"2026-10-02T08:00:00Z","prerelease":false,"draft":false,"body":"a release without a tag in git"}]
J

# ---- adding ----
gives 2 'a version that is not one' add owner/rates@newest --yes
gives 2 'nothing after the @' add owner/rates@ --yes
says 'version 1.1.0 of the plugin' 'the plan names the version' add owner/rates@1.1.0
says 'there is no version 5.0.0; the newest ones are 2.0.0-beta.1, 1.2.0, 1.1.0, 1.0.0' 'an unknown version' add owner/rates@5.0.0 --yes
gives 6 'an unknown version fails' add owner/rates@5.0.0 --yes
json '.ok and .data.version == "1.2.0"' 'add takes the newest release, not a test version and not the newest files' add owner/rates --yes
gives 0 'remove' remove weather --yes
[[ -z "$(ls -A "$tmp/state/bxos/plugins/releases" 2>/dev/null)" ]] || fail 'remove keeps the notes'
json '.ok and .data.version == "1.1.0"' 'add one version, although a branch has its name' add owner/rates@v1.1.0 --yes
[[ "$(jq -r .plugins.weather.commit "$registry")" == "$(git_ rev-parse '1.1.0^{commit}')" ]] || fail 'the commit of a tag with a message'
[[ -z "$(find "$tmp/data/bxos/plugins" -maxdepth 1 -name '.getting*')" ]] || fail 'a folder was left behind'

# ---- the list and the notes ----
json '.data | .kept == false and .source == "github" and .version == "1.1.0" and ([.versions[].version] == ["2.0.0-beta.1", "1.2.0", "1.1.0", "1.0.0"])' 'the versions, the highest first' versions weather
json '.data.versions | (.[0] | .test and (.new | not) and .day == "December 30, 2026") and (.[1] | .new and .page == "https://github.com/owner/rates/releases/tag/v1.2.0") and (.[2] | .on and (.older | not)) and (.[3] | .older and .day == "" and .notes == [] and .page == "")' 'what each version is' versions weather
json '.data.versions | length == 1 and (.[0].notes == ["Highlights", "• A chart of the last days", "• Fixed [31mred text"])' 'the notes are plain text' versions weather 1.2.0
says '1.2.0          November 14, 2026   new' 'the list in words' versions weather
says 'BxOS does not check them' 'who wrote the notes' versions weather 1.2.0
gives 2 'the notes of an unknown version' versions weather 8.0.0
before="$(grep -c api.github.com "$CALLS")"; plugins versions weather >/dev/null; [[ "$(grep -c api.github.com "$CALLS")" == "$before" ]] || fail 'GitHub is asked again within the hour'
grep api.github.com "$CALLS" | sort -u | diff - <(echo 'curl -fsSL --max-time 10 https://api.github.com/repos/owner/rates/releases?per_page=100') || fail 'what GitHub is asked'

# ---- the newest release ----
json '.data.plugins[0] | .state == "ready" and .version == "1.2.0" and .change == "minor"' 'a look offers the newest release' update --check
json '.data.plugins[0] | .state == "waiting" and .version == "1.2.0" and .tag == "v1.2.0" and .news == [{"version": "1.2.0", "notes": ["Highlights", "• A chart of the last days", "• Fixed [31mred text"]}]' 'the plan has the notes' update weather
says 'What is new, from the author:' 'the plan in words' update weather
gives 0 'update' update weather --yes
json '.data.version == "1.2.0" and .data.previous.version == "1.1.0"' 'after the update' show weather
json '.data.plugins[0].state == "current"' 'a test version is not offered' update weather --yes

# ---- one version, older or newer ----
json '.data.plugins[0] | .state == "waiting" and .change == "older" and .version == "1.0.0" and .news == []' 'the plan of an older version' update weather@1.0.0
gives 0 'an older version' update weather@1.0.0 --yes
json '.data.version == "1.0.0" and .data.previous.version == "1.2.0" and .data.available == {}' 'the older version is there' show weather
json '.data.plugins[0].state == "current"' 'the version that was left is not offered' update --check
json '.data.plugins[0] | .state == "waiting" and .news == [{"version": "1.1.0", "notes": ["• Second"]}]' 'the version between: --yes shows its first review, with the notes' update weather@1.1.0 --yes
gives 0 'the version between' update weather@1.1.0 --yes
[[ "$(jq -r .plugins.weather.left "$registry")" == 1.2.0 ]] || fail 'the version that was left first is forgotten'
json '.data.plugins[0].state == "current"' 'and still not offered' update --check
json '.data.change == "older" and .data.to == "1.0.0"' 'back after that' back weather
gives 0 'the version before the change' back weather --yes
[[ "$(jq -r .plugins.weather.left "$registry")" == 1.2.0 ]] || fail 'going back forgets a higher version that was left'
gives 2 'a test version, when asked for' update weather@2.0.0-beta.1 --yes
gives 0 'the test version' update weather@2.0.0-beta.1 --yes
jq -e '.plugins.weather | has("left") | not' "$registry" >/dev/null || fail 'a higher version forgets what was left'
json '.data.plugins[0].state == "current"' 'after a test version there is nothing newer' update --check
json '.data.change == "older"' 'back is to the older version' back weather
gives 0 'the same version again' update weather@2.0.0-beta.1
says 'is 2.0.0-beta.1 already' 'the same version in words' update weather@2.0.0-beta.1
gives 6 'an unknown version' update weather@4.0.0
gives 2 'a wrong version' update weather@new
gives 2 'a look at one version' update weather@1.0.0 --check
plugins update weather@1.0.0 >/dev/null || true; gives 0 'down again' update weather@1.0.0 --yes
json '.data.change == "prerelease" or .data.change == "major"' 'the version before can be the newer one' back weather
text="$(plugins back weather || true)"; [[ "$text" != *'may not understand'* ]] || fail "the newer version is called older: $text"

# ---- staying on a version ----
release 2.1.0 v2.1.0
json '.data.plugins[0] | .state == "ready" and .version == "2.1.0"' 'a version above the one that was left is offered' update --check
gives 2 'keep is a plan' keep weather
gives 0 'keep' keep weather --yes
json '.data.plugins[0] | .kept and .available == {}' 'a kept plugin offers nothing' list
json '.data.plugins[0].state == "kept"' 'nor does a look' update --check
says 'is kept at 1.0.0' 'nor an update' update weather --yes
: > "$CALLS"; plugins update --check --notify >/dev/null; grep -q notification-show "$CALLS" && fail 'a notice about a kept plugin'
json '.data.kept and (.data.versions[0] | .new and .version == "2.1.0")' 'the list still has all versions' versions weather
plugins update weather@1.1.0 >/dev/null || true; gives 0 'another version can be chosen' update weather@1.1.0 --yes
json '.data.kept and .data.version == "1.1.0"' 'and it is kept there' show weather
gives 0 'not any more' keep weather --off --yes
json '.data.plugins[0] | .state == "ready" and .version == "2.1.0"' 'new versions are offered again' update --check
gives 2 'versions of an unknown plugin' versions nothing

# ---- what GitHub says, and when it says nothing ----
jq '[{"tag_name":"v2.1.0","published_at":"2027-01-01T08:00:00Z","prerelease":true,"draft":false,"body":"x"}] + .' "$ANSWER" > "$tmp/new.json"; mv "$tmp/new.json" "$ANSWER"; fresh
json '.data.plugins[0].state == "current"' 'a release that its author calls a test version is not offered' update --check
json '.data.versions[0] | .test and (.new | not)' 'and the list says so' versions weather
mv "$ANSWER" "$ANSWER.off"
jq '.time = 1' "$tmp/state/bxos/plugins/releases/owner,rates.json" > "$tmp/new.json"; mv "$tmp/new.json" "$tmp/state/bxos/plugins/releases/owner,rates.json"
json '.data.source == "github" and .data.versions[0].test' 'an older answer is used when GitHub is silent' versions weather
fresh; json '.ok and .data.source == "silent" and (.data.versions | length == 5) and (.data.note | test("did not answer"))' 'versions without notes' versions weather
before="$(grep -c api.github.com "$CALLS")"; json '.data.source == "silent"' 'still silent' versions weather; [[ "$(grep -c api.github.com "$CALLS")" == "$before" ]] || fail 'GitHub is asked again right after it was silent'
fresh; echo 'not json' > "$ANSWER"; json '.data.source == "silent"' 'an answer that is not JSON' versions weather
mv "$ANSWER.off" "$ANSWER"
# more than a hundred releases: the rest is on the next page
mv "$ANSWER" "$ANSWER.2"; jq -n '[range(100) | {tag_name: "other-\(.)", published_at: "", prerelease: false, draft: false, body: ""}]' > "$ANSWER"; fresh
json '.data.source == "github" and .data.versions[0].test and .data.versions[1].test and .data.versions[2].day == "November 14, 2026"' 'the releases of the second page' versions weather
json '.data.plugins[0].state == "current"' 'a test version on the second page is not offered' update --check
mv "$ANSWER.2" "$ANSWER.off"; fresh; json '.data.source == "silent"' 'half an answer is no answer' versions weather
mv "$ANSWER.off" "$ANSWER"; fresh

# ---- a wrong tag ----
git_ tag v2.2.0; fresh
json '.data.plugins[0].state == "ready"' 'a look trusts the tag' update --check
says 'marked these files as 2.2.0, but its plugin.json says 2.1.0' 'the files say another version' update weather --yes
json '.data.plugins[0].state == "current"' 'and it is not offered again' update --check
json '.data.version == "1.1.0"' 'nothing changed' show weather
gives 0 'remove' remove weather --yes

# ---- elsewhere, and without marks ----
source="$tmp/repositories/plain"; cp -r "$root/tests/lib/plugins/weather" "$source"; git -C "$source" init -q; release 1.0.0
: > "$CALLS"; gives 0 'add without marks' add "$source" --yes
json '.data.source == "elsewhere" and (.data.versions | length == 1) and .data.versions[0].on and (.data.note | test("did not mark any"))' 'the versions without marks' versions weather
says 'did not mark any versions' 'a version without marks' update weather@2.0.0
release 1.1.0
json '.data.plugins[0] | .state == "ready" and .version == "1.1.0"' 'the newest files, as before' update --check
release 1.2.0 v1.2.0
json '.data.plugins[0] | .state == "ready" and .version == "1.2.0"' 'the first mark' update --check
json '(.data.versions | map(.version)) == ["1.2.0", "1.0.0"] and .data.versions[1].on and (.data.note | test("not on GitHub"))' 'the installed version is in the list without a mark' versions weather
grep -q github.com "$CALLS" && fail 'GitHub is asked about a plugin from elsewhere'
gives 0 'remove' remove weather --yes

# ---- only test versions ----
source="$tmp/repositories/early"; cp -r "$root/tests/lib/plugins/weather" "$source"; git -C "$source" init -q; release 1.0.0-beta.1 v1.0.0-beta.1; release 1.0.0
gives 6 'only test versions: nothing is chosen for you' add "$source" --yes
says '@1.0.0-beta.1 --yes' 'it says how to get one' add "$source" --yes
gives 0 'a test version, when asked for' add "$source@1.0.0-beta.1" --yes
json '.data.plugins[0].state == "current"' 'the files without a tag are not offered' update --check
json '.data.plugins[0].state == "current"' 'nor by an update' update weather
echo "plugin-versions-test ok"
