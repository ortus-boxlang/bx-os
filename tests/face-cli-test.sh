#!/usr/bin/env bash
# The bxos-face program (packaging/bxos-face) with recorded frames as the camera (BXOS_FACE_FRAMES) and a fake IR light config.
# The frames in packaging/bxos-face/tests/frames are drawn shapes, not photos of people: live/ has the face brighter with the light
# on than off, replay/ has both frames the same (a screen or a print).
# Usage: face-cli-test.sh BXOS_FACE_BINARY
#   The first part needs no models. The face checks need the two models: BXOS_FACE_TEST_MODELS=DIR holding them, else they are
#   downloaded with `bxos-face models fetch` (the pinned commit and SHA-256); when the download cannot reach Hugging Face that part is
#   skipped with a notice (a wrong checksum fails). The service part also needs cargo (it builds the socket helper in pam/examples).
. "$(dirname "$0")/lib/harness.sh"
package="$root/packaging/bxos-face"
frames="$package/tests/frames"
state="$tmp/state"
printf '{ "unit": 14, "selector": 6, "on": [1, 3, 3, 0, 0, 0, 0, 0, 0], "off": [1, 3, 0, 0, 0, 0, 0, 0, 0] }\n' > "$tmp/emitter.json"
run() {
	env BXOS_FACE_STATE="$state" BXOS_FACE_MODELS_JSON="${MODELS_JSON:-$package/models.json}" BXOS_FACE_EMITTER="${EMITTER:-$tmp/emitter.json}" \
		BXOS_FACE_FRAMES="${FRAMES:-$frames/live}" BXOS_FACE_MODELS_URL="${MODELS_URL:-}" "$binary" "$@"
}
json() { run "$@" --json 2>/dev/null || true; }

# --- without models
want="$(sed -n 's/^pkgver=//p' "$package/PKGBUILD")"
[[ "$(run version)" == "bxos-face $want" ]] || fail "the version is not the PKGBUILD's $want: $(run version)"
out="$(json status)"
jq -e '.camera == { present: true, name: "Recorded frames", device: $d, ir: true, emitter: true }' --arg d "$frames/live" <<<"$out" >/dev/null || fail "status camera: $out"
jq -e '.models.installed == false and .models.version == "yunet-2023mar+sface-2021dec" and .models.size_mb > 30 and .users == []' <<<"$out" >/dev/null || fail "status models: $out"
[[ "$(EMITTER="$tmp/none.json" json status | jq -r .camera.emitter)" == false ]] || fail 'a missing emitter config counts as light control'
printf '{ "unit": 14, "selector": 6, "on": [1, 3], "off": [1] }\n' > "$tmp/bad-emitter.json"
[[ "$(EMITTER="$tmp/bad-emitter.json" json status | jq -r .camera.emitter)" == false ]] || fail 'on and off of different lengths count as light control'
[[ "$(code verify)" == 2 && "$(code enroll)" == 2 && "$(code delete)" == 2 && "$(code nosuch)" == 2 ]] || fail 'usage errors are not exit 2'
[[ "$(code verify '../etc/passwd')" == 2 && "$(code enroll '.hidden')" == 2 ]] || fail 'an unsafe user name is not a usage error'
[[ "$(code verify sam)" == 4 ]] || fail 'verify without templates is not exit 4'
[[ "$(EMITTER="$tmp/none.json" code enroll sam)" == 4 ]] || fail 'enroll without IR light control is not exit 4'
[[ "$(json delete sam)" == '{"removed":[]}' ]] || fail 'delete of nobody'
# the download: a file mirror with one small file listed by its SHA-256, then a wrong checksum
mkdir -p "$tmp/mirror"; printf 'not a model\n' > "$tmp/mirror/tiny.onnx"
sum="$(sha256sum "$tmp/mirror/tiny.onnx" | cut -d' ' -f1)"
printf '{ "version": "test", "files": [ { "name": "tiny.onnx", "repo": "x/y", "commit": "0", "sha256": "%s", "size": 12, "license": "MIT" } ] }\n' "$sum" > "$tmp/models-ok.json"
printf '{ "version": "test", "files": [ { "name": "tiny.onnx", "repo": "x/y", "commit": "0", "sha256": "%s", "size": 12, "license": "MIT" } ] }\n' "$(printf '0%.0s' {1..64})" > "$tmp/models-bad.json"
out="$(MODELS_JSON="$tmp/models-ok.json" MODELS_URL="file://$tmp/mirror" json models fetch)"
jq -e '. == { installed: true, version: "test", size_mb: 0 }' <<<"$out" >/dev/null || fail "models fetch from a mirror: $out"
[[ -f "$state/models/tiny.onnx" && ! -e "$state/models/tiny.onnx.part" ]] || fail 'the fetched model is not in place'
rm -f "$state/models/tiny.onnx"
out="$(MODELS_JSON="$tmp/models-bad.json" MODELS_URL="file://$tmp/mirror" json models fetch)"
grep -q '"error":"checksum mismatch' <<<"$out" || fail "a wrong checksum was accepted: $out"
[[ "$(MODELS_JSON="$tmp/models-bad.json" MODELS_URL="file://$tmp/mirror" code models fetch)" == 6 ]] || fail 'a wrong checksum is not exit 6'
[[ ! -e "$state/models/tiny.onnx" && ! -e "$state/models/tiny.onnx.part" ]] || fail 'a file with a wrong checksum was kept'
[[ "$(MODELS_URL="http://example.invalid" code models fetch)" == 6 ]] || fail 'a plain http mirror was used'

# --- with models
models="${BXOS_FACE_TEST_MODELS:-}"
if [[ -n "$models" ]]; then
	mkdir -p "$state/models"; cp "$models"/face_detection_yunet_2023mar.onnx "$models"/face_recognition_sface_2021dec.onnx "$state/models/"
else
	out="$(json models fetch)"
	if [[ "$(jq -r .installed <<<"$out")" != true ]]; then
		grep -q 'checksum mismatch' <<<"$out" && fail "the pinned models do not match models.json: $out"
		echo "face cli: the models could not be downloaded, the face checks are skipped ($(jq -r .error <<<"$out"))"
		echo 'face cli tests passed (without models)'
		exit 0
	fi
fi
[[ "$(json status | jq -r .models.installed)" == true ]] || fail 'the models are not installed'
out="$(run enroll sam --json)"
[[ "$(head -1 <<<"$out")" == '{"step":"look straight"}' && "$(grep -c '"step"' <<<"$out")" == 5 ]] || fail "enroll steps: $out"
jq -e '.user == "sam" and .poses == 5 and .quality > 0.5' <<<"$(tail -1 <<<"$out")" >/dev/null || fail "enroll: $out"
[[ "$(stat -c %a "$state/sam.json")" == 600 && "$(stat -c %a "$state")" == 700 ]] || fail 'the templates are not root-only'
jq -e '.poses | length == 5 and all(.embedding | length == 128)' "$state/sam.json" >/dev/null || fail 'the template file is not 5 x 128 numbers'
out="$(json verify sam)"
jq -e '.match == true and .live == true and .score > 0.9 and (.ms | type == "number")' <<<"$out" >/dev/null || fail "verify: $out"
out="$(FRAMES="$frames/replay" json verify sam)"
jq -e '.match == false and .live == false' <<<"$out" >/dev/null || fail "a replay passed liveness: $out"
out="$(EMITTER="$tmp/none.json" json verify sam)"
jq -e '.match == false and .live == false' <<<"$out" >/dev/null || fail "no IR light control passed liveness: $out"
mkdir -p "$tmp/empty"
[[ "$(FRAMES="$tmp/empty" code verify sam --timeout=500)" == 124 ]] || fail 'no frames is not exit 124'
# someone else: a template far from the face seen
cp "$state/sam.json" "$tmp/sam.good"
jq -c '.poses |= map(.embedding |= ([1] + [range(127) | 0]))' "$tmp/sam.good" > "$state/sam.json"
out="$(json verify sam)"
jq -e '.match == false and .live == true and .score < 0.36' <<<"$out" >/dev/null || fail "another face matched: $out"
cp "$tmp/sam.good" "$state/sam.json"
out="$(json status)"
jq -e '.users == [ { user: "sam", poses: 5 } ]' <<<"$out" >/dev/null || fail "status users: $out"

# --- the service
command -v cargo >/dev/null || { echo 'face cli: cargo is missing, the service part is skipped'; echo 'face cli tests passed (without the service)'; exit 0; }
(cd "$package/pam" && CARGO_TARGET_DIR="${FACE_TARGET:-$tmp/target}" cargo build --quiet --release --example face_socket)
helper="${FACE_TARGET:-$tmp/target}/release/examples/face_socket"
me="$(id -un)"
cp "$tmp/sam.good" "$state/$me.json"
chmod 755 "$tmp"
socket="$tmp/face.sock"
BXOS_FACE_SOCKET="$socket" BXOS_FACE_IDLE=20 run serve & server=$!
trap 'kill "$server" 2>/dev/null || true; rm -rf "${tmp:?}"' EXIT
for _ in $(seq 100); do [[ -S "$socket" ]] && break; sleep 0.1; done
[[ -S "$socket" ]] || fail 'the service did not start'
[[ "$(stat -c %a "$socket")" == 666 ]] || fail 'the socket is not 0666'
ask() { "$helper" ask "$socket" "$1"; }
[[ "$(ask "{\"op\":\"verify\",\"user\":\"$me\",\"service\":\"greetd\"}")" == '{"result":"match"}' ]] || fail 'the service did not match'
[[ "$(ask "{\"op\":\"verify\",\"user\":\"$me\",\"service\":\"sudo\"}")" == '{"result":"unavailable"}' ]] || fail 'the service answered for sudo'
[[ "$(ask "{\"op\":\"verify\",\"user\":\"../$me\",\"service\":\"greetd\"}")" == '{"result":"unavailable"}' ]] || fail 'an unsafe user name was checked'
[[ "$(ask 'not json')" == '{"result":"error"}' ]] || fail 'garbage was not an error'
if [[ "$(id -u)" == 0 ]]; then
	ask '{"op":"status"}' | jq -e '.result == "ok" and (.data.users | length) >= 1' >/dev/null || fail 'root could not ask for the status'
	if command -v setpriv >/dev/null; then
		other() { setpriv --reuid=65534 --regid=65534 --clear-groups "$helper" ask "$socket" "$1"; }
		[[ "$(other '{"op":"status"}')" == '{"result":"denied"}' ]] || fail 'another user got the status'
		[[ "$(other '{"op":"delete","user":"sam"}')" == '{"result":"denied"}' ]] || fail 'another user could delete'
		[[ "$(other '{"op":"verify","user":"sam","service":"greetd"}')" == '{"result":"unavailable"}' ]] || fail 'another user could check sam'
	fi
else
	[[ "$(ask '{"op":"status"}')" == '{"result":"denied"}' ]] || fail 'a user got the status'
	[[ "$(ask '{"op":"enroll","user":"sam"}')" == '{"result":"denied"}' ]] || fail 'a user could enroll'
	[[ "$(ask '{"op":"verify","user":"root","service":"greetd"}')" == '{"result":"unavailable"}' ]] || fail 'a user could check root'
fi
# five failures in a row lock the face for that user, a match included, and no answer carries a score
jq -c '.poses |= map(.embedding |= ([1] + [range(127) | 0]))' "$tmp/sam.good" > "$state/$me.json"
for i in 1 2 3 4 5; do
	a="$(ask "{\"op\":\"verify\",\"user\":\"$me\",\"service\":\"greetd\"}")"
	[[ "$a" == '{"result":"nomatch"}' ]] || fail "failure $i answered $a"
done
cp "$tmp/sam.good" "$state/$me.json"
[[ "$(ask "{\"op\":\"verify\",\"user\":\"$me\",\"service\":\"greetd\"}")" == '{"result":"unavailable"}' ]] || fail 'the face was not locked after 5 failures'
jq -e --arg u "$me" '.[$u].until > now' "$state/.lockout.json" >/dev/null || fail 'the lock is not saved'
[[ "$(stat -c %a "$state/.lockout.json")" == 600 ]] || fail 'the lockout file is not root-only'
run delete "$me" >/dev/null
jq -e --arg u "$me" 'has($u) | not' "$state/.lockout.json" >/dev/null || fail 'delete did not clear the lock'
kill "$server" 2>/dev/null || true
echo 'face cli tests passed'
