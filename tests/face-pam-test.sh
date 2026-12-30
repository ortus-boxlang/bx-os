#!/usr/bin/env bash
# pam_bxos_face.so (packaging/bxos-face/pam) with pamtester and a fake bxos-face service (pam/examples/face_socket.rs): a match signs in;
# nomatch, no service, a slow service, an unlisted PAM service, an odd user name and a garbage answer all fall through to the next line.
# Usage: face-pam-test.sh [TARGET_DIR]   builds the module and the helper with cargo into TARGET_DIR (default: a scratch folder).
# Needs pamtester and cargo, and root or sudo to write two files in /etc/pam.d (removed at the end). Skips when pamtester is missing.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
command -v pamtester >/dev/null || { echo 'face pam: pamtester is not installed, skipped'; exit 0; }
command -v cargo >/dev/null || fail 'cargo is required'
if [[ "$(id -u)" == 0 ]]; then as_root=(); else as_root=(sudo -n); fi
tmp="$(mktemp -d)"
names=("bxos-face-test-$$" "bxos-face-sudo-$$")
cleanup() {
	[[ -z "${server:-}" ]] || kill "$server" 2>/dev/null || true
	for n in "${names[@]}"; do "${as_root[@]}" rm -f "/etc/pam.d/$n"; done
	rm -rf "${tmp:?}"
}
trap cleanup EXIT
target="${1:-$tmp/target}"
(cd "$root/packaging/bxos-face/pam" && CARGO_TARGET_DIR="$target" cargo build --quiet --release --lib --example face_socket)
module="$target/release/libpam_bxos_face.so"
helper="$target/release/examples/face_socket"
[[ -f "$module" && -x "$helper" ]] || fail 'the module or the helper was not built'
chmod 755 "$tmp"
socket="$tmp/face.sock"
# the first file is a listed service; the second has the same line but its own name is not in services=, as sudo would be
for n in "${names[@]}"; do
	printf 'auth sufficient %s socket=%s services=%s timeout=1 # bxos face\nauth required pam_deny.so\naccount required pam_permit.so\n' \
		"$module" "$socket" "${names[0]}" | "${as_root[@]}" tee "/etc/pam.d/$n" >/dev/null
done
# serve ANSWER [DELAY_MS]: (re)starts the fake service
serve() {
	[[ -z "${server:-}" ]] || { kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; }
	rm -f "$socket" "$socket.log"
	"$helper" serve "$socket" "$1" "${2:-0}" & server=$!
	for _ in $(seq 50); do [[ -S "$socket" ]] && return 0; sleep 0.1; done
	fail 'the fake service did not start'
}
stop() { kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; server=""; rm -f "$socket"; }
auth() { pamtester "$1" "$2" authenticate >/dev/null 2>&1; }

serve '{"result":"match"}'
auth "${names[0]}" sam || fail 'a match did not sign in'
grep -Fqx "{\"op\":\"verify\",\"user\":\"sam\",\"service\":\"${names[0]}\"}" "$socket.log" || fail "the request line is wrong: $(cat "$socket.log")"

serve '{"result":"nomatch"}'
! auth "${names[0]}" sam || fail 'nomatch signed in'

serve '{"result":"unavailable"}'
! auth "${names[0]}" sam || fail 'unavailable signed in'

serve 'garbage {"result":"match"}'
! auth "${names[0]}" sam || fail 'a garbage answer signed in'

stop
! auth "${names[0]}" sam || fail 'signed in with no service'

serve '{"result":"match"}' 3000
start=$SECONDS
! auth "${names[0]}" sam || fail 'a match after the timeout signed in'
(( SECONDS - start <= 3 )) || fail "the timeout did not stop the wait ($((SECONDS - start)) s)"

serve '{"result":"match"}'
! auth "${names[1]}" sam || fail 'an unlisted PAM service signed in'
[[ ! -s "$socket.log" ]] || fail 'an unlisted PAM service asked the service'
for bad in 'sam"x' '-sam' '..' 'sam x'; do
	! auth "${names[0]}" "$bad" || fail "the user name $bad signed in"
done
[[ ! -s "$socket.log" ]] || fail "an odd user name reached the service: $(cat "$socket.log")"
echo 'face pam tests passed'
