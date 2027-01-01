#!/usr/bin/env bash
# `bxos backup machine ...` and the folder choices with the real restic: one home is saved and brought back into the empty home of another user.
# The package managers, dconf and the scheduler service are fakes. Usage: backup-machine-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
if ! command -v restic >/dev/null; then
	[[ -z "${CI:-}" ]] || fail 'restic is not installed, and CI must run this test'
	echo 'backup-machine-test: SKIPPED, restic is not installed'; exit 0
fi
export LOG="$tmp/log"; : > "$LOG"
A="$tmp/home/ana"; B="$tmp/home/luis"; DISK="$tmp/My Disk"
mkdir -p "$A" "$B" "$DISK" "$tmp/state-a" "$tmp/state-b"
stub_id
# the packages of each computer are a file with their names, and installing one adds it
cat > "$tmp/bin/pacman" <<'F'
#!/usr/bin/env bash
echo "pacman $*" >> "$LOG"
case "$1" in
  -Qqe) grep -v '^-' "$PACKAGES" ;;
  -Qqm) [[ -f "$PACKAGES.foreign" ]] && cat "$PACKAGES.foreign" ;;
  -Q|-Qq) grep -v '^-' "$PACKAGES" | sed 's/$/ 1.0-1/' ;;
  -Slq) printf 'git\nfirefox\nbtop\nneovim\nnvidia-dkms\nbroken\n' ;;
  -S) shift; for p in "$@"; do case "$p" in -*) ;; broken) echo "error: broken conflicts"; exit 1 ;; esac; done
      for p in "$@"; do [[ "$p" == -* ]] || echo "$p" >> "$PACKAGES"; done ;;
esac
exit 0
F
cat > "$tmp/bin/yay" <<'F'
#!/usr/bin/env bash
echo "yay $*" >> "$LOG"
for p in "$@"; do case "$p" in -*) ;; gone-aur) echo "==> ERROR: no AUR package found for gone-aur"; exit 1 ;; *) echo "$p" >> "$PACKAGES" ;; esac; done
F
cat > "$tmp/bin/dconf" <<'F'
#!/usr/bin/env bash
if [[ "$1" == dump ]]; then cat "$DCONF" 2>/dev/null; else cat > "$DCONF"; fi
F
cat > "$tmp/bin/flatpak" <<'F'
#!/usr/bin/env bash
echo "flatpak $*" >> "$LOG"
case "$1" in list) cat "$PACKAGES.flatpak" 2>/dev/null ;; install) echo "${@: -1}" >> "$PACKAGES.flatpak" ;; esac
exit 0
F
printf '#!/usr/bin/env bash\necho "self $*" >> "$LOG"\n' > "$tmp/bin/bxos"
printf '#!/usr/bin/env bash\necho "notify $*" >> "$LOG"\n' > "$tmp/bin/notify-send"
chmod +x "$tmp/bin"/*; stub_sudo
printf 'git\nfirefox\nbtop\nnvidia-dkms\nspotify\ngone-aur\nretired\n' > "$tmp/packages-a"; printf 'spotify\ngone-aur\n' > "$tmp/packages-a.foreign"; echo org.gimp.GIMP > "$tmp/packages-a.flatpak"
printf 'git\n' > "$tmp/packages-b"
# as HOME NAME COMMAND...: one computer. The keys are kept in private files, because there is no keyring here
as() { local home="$1" name="$2"; shift 2; env HOME="$home" USER="$name" BXOS_SELF="$tmp/bin/bxos" PATH="$tmp/bin:$PATH" PACKAGES="$tmp/packages-${name:0:1}" DCONF="$tmp/dconf-$name" RESTIC_CACHE_DIR="$tmp/cache" "$@"; }
a() { as "$A" a "$binary" "$@"; }
b() { as "$B" b "$binary" "$@"; }
run() { "$@"; }
mv "$tmp/packages-a" "$tmp/p"; mv "$tmp/p" "$tmp/packages-a"

# ---- the computer of ana ----
mkdir -p "$A/.config/bxos/themes/sunset" "$A/.config/bxos/plugins" "$A/.config/hypr" "$A/.config/nvim/.git" "$A/.local/share/bxos/wallpapers" "$A/.local/state/bxos/plugins/storage/clock" "$A/Documents/old" "$A/Documents/taxes [2026]" "$A/Pictures" "$A/.ssh" "$A/Music" "$A/Projects/app/node_modules" "$A/work/mine"
echo 'theme = sunset' > "$A/.config/bxos/themes/sunset/colors.toml"
echo "{\"wallpaper\":\"$A/.local/share/bxos/wallpapers/sea.png\"}" > "$A/.config/bxos/look.json"
echo '{"screens":1}' > "$A/.config/bxos/display.json"
echo 'bind = a' > "$A/.config/hypr/hyprland.conf"; echo old-screen > "$A/.config/hypr/monitors.conf"; echo secret-history > "$A/.config/nvim/.git/x"; echo 'set nu' > "$A/.config/nvim/init.vim"
echo sea > "$A/.local/share/bxos/wallpapers/sea.png"; echo kept-value > "$A/.local/state/bxos/plugins/storage/clock/values.json"; echo '{"zone":"UTC"}' > "$A/.config/bxos/plugins/clock.json"
echo 'alias ll=ls' > "$A/.bashrc"; echo report > "$A/Documents/report.txt"; echo junk > "$A/Documents/old/junk.txt"; echo tax > "$A/Documents/taxes [2026]/a.txt"; echo cat > "$A/Pictures/cat.jpg"; echo key > "$A/.ssh/id_test"; echo song > "$A/Music/song.ogg"; echo dep > "$A/Projects/app/node_modules/x"; echo code > "$A/Projects/app/main.bx"
printf '[org/gnome/desktop/interface]\ncursor-size=24\n' > "$tmp/dconf-a"
jq -n --arg mine "$A/work/mine" '{plugins:{clock:{enabled:true,folder:"/nowhere",developed:false,address:"https://example.invalid/clock",commit:"abc",title:"Clock",views:[]},mine:{enabled:true,folder:$mine,developed:true,address:"",commit:"",title:"Mine",views:[]}}}' > "$A/.config/bxos/plugins.json"
echo '{"name":"mine","version":"0.1.0","title":"Mine"}' > "$A/work/mine/plugin.json"
printf 'top secret' > "$tmp/value"; a secrets set DEMO_API_KEY --from-file="$tmp/value" >/dev/null

# ---- setup ----
echo 'correct horse battery' > "$tmp/pass"; echo short > "$tmp/short"; echo 'another wrong one' > "$tmp/wrong"
[[ "$(code a backup machine now --yes)" == 4 ]] || fail 'saving needs a place first'
a backup machine --json | jq -e '.data.ready == false and (.data.parts | map(.id)) == ["settings","themes","wallpapers","keys","apps","plugins"]' >/dev/null || fail 'status before setup'
[[ "$(code a backup machine setup --place="$tmp/none" --yes)" == 4 ]] || fail 'a folder that is not there'
[[ "$(code a backup machine setup --place="$DISK" --passphrase-file="$tmp/pass")" == 2 && ! -e "$DISK/bxos-backup" ]] || fail 'setup without --yes is a plan'
[[ "$(code a backup machine setup --place="$DISK" --passphrase-file="$tmp/short" --yes)" == 2 ]] || fail 'a short passphrase is refused'
[[ "$(code a backup machine setup --place="$DISK" --without=nothing)" == 2 ]] || fail 'an unknown part is refused'
a backup machine setup --place="$DISK" --passphrase-file="$tmp/pass" --yes > "$tmp/out" || fail "setup: $(cat "$tmp/out")"
[[ -f "$DISK/bxos-backup/config" ]] || fail 'the place was not made'
! grep -rqs 'correct horse' "$A" || fail 'the passphrase was written somewhere'
a backup machine --json | jq -e '.data.ready and .data.place == "my-disk" and .data.schedule == "daily"' >/dev/null || fail 'status after setup'

# ---- folders and files ----
a backup data folders --json > "$tmp/j"; jq -e '(.data.entries | map(select(.name == "Documents")) | .[0].state) == "all" and (.data.entries | map(select(.name == "Music")) | .[0].state) == "none" and (.data.entries | map(.label) | index("SSH keys")) != null and (.data.entries | map(.name) | index(".config")) == null and .data.hidden_count >= 2 and .data.loose.count == 1' "$tmp/j" >/dev/null || fail "folders: $(cat "$tmp/j")"
a backup data untick "$A/Documents/old" >/dev/null; a backup data tick Music/song.ogg >/dev/null
a backup data folders Documents --json | jq -e '.data.entries | map({(.name): .state}) | add | .old == "none" and ."taxes [2026]" == "all" and ."report.txt" == "all"' >/dev/null || fail 'untick inside a saved folder'
a backup data folders --hidden --sizes --json | jq -e '(.data.entries | map({(.name): .state}) | add | .Documents == "some" and .Music == "some" and .".config" == "none") and .data.saved_size > 0 and .data.free > 0 and ([.data.entries[] | select(.type == "folder" and .size < 0)] | length) == 0' >/dev/null || fail 'partly saved folders and sizes'
mkdir -p "$A/Documents/old/deep/er"; echo x > "$A/Documents/old/deep/er/x"; echo y > "$A/Documents/old/deep/y"
a backup data tick Documents/old/deep/er --json | jq -e '.data.left_out == ["Documents/old/junk.txt","Documents/old/deep/y"]' >/dev/null || fail 'tick inside a folder that is left out'
a backup data untick Documents/old --json | jq -e '.data.left_out == ["Documents/old"]' >/dev/null || fail 'untick it again'
a backup data untick "Documents/taxes [2026]" >/dev/null; a backup data tick "Documents/taxes [2026]" --json | jq -e '.data.left_out == ["Documents/old"]' >/dev/null || fail 'a name with brackets'
a backup data folders --search=MUS --limit=1 --json | jq -e '.data.total == 1 and .data.entries[0].name == "Music"' >/dev/null || fail 'search'
[[ "$(code a backup data tick /etc)" == 2 && "$(code a backup data tick ../x)" == 2 && "$(code a backup data tick nope)" == 4 && "$(code a backup data untick '~')" == 2 ]] || fail 'paths outside home are refused'

# ---- saving ----
a secrets list --json > "$tmp/keys"; # the demo key and the password of the place itself
a backup machine now --yes > "$tmp/out" || fail "now: $(cat "$tmp/out")"
grep -q '2 passwords and keys' "$tmp/out" && grep -q 'Your files are saved too' "$tmp/out" || fail "now says what it saved: $(cat "$tmp/out")"
jq -r ".. | .name? // empty" "$tmp/keys" | sort -u > "$tmp/names"; [[ "$(wc -l < "$tmp/names")" == 2 ]] && grep -qx DEMO_API_KEY "$tmp/names" && grep -qi "my.disk" "$tmp/names" || fail "the two keys: $(cat "$tmp/names")"
! find /dev/shm "${XDG_RUNTIME_DIR:-/nonexistent}" -name bxos-machine-notes -path '*bxos-a*' 2>/dev/null | grep -q . || fail 'the notes with the keys stayed behind'
a backup machine now --scheduled --yes | grep -q 'Saved already' || fail 'the scheduler does not save twice a day'
R() { RESTIC_REPOSITORY="$DISK/bxos-backup" RESTIC_PASSWORD='correct horse battery' RESTIC_CACHE_DIR="$tmp/cache" restic "$@"; }
R ls latest --tag bxos-machine > "$tmp/ls"
for wanted in sunset/colors.toml wallpapers/sea.png storage/clock/values.json nvim/init.vim work/mine/plugin.json notes/keys.env; do grep -qF "$wanted" "$tmp/ls" || fail "not saved: $wanted"; done
for never in display.json monitors.conf nvim/.git; do ! grep -qF "$never" "$tmp/ls" || fail "saved, but should not be: $never"; done
R ls latest --tag bxos > "$tmp/ls"; grep -q 'song.ogg' "$tmp/ls" && grep -q 'taxes \[2026\]/a.txt' "$tmp/ls" && ! grep -q 'junk.txt\|node_modules' "$tmp/ls" || fail "files: $(cat "$tmp/ls")"
a backup machine list --json | jq -e '.data.backups | length == 1' >/dev/null || fail 'list'
a backup data list --json | jq -e '.data.snapshots | length == 1' >/dev/null || fail 'the list of files does not show machines'
a backup status --json | jq -e '.data.rows | map(select(.id == "machine")) | .[0].health == "ok"' >/dev/null || fail 'the status has a row for the machine'
a backup timeline --json | jq -e '(.data.rows | map(select(.id == "machine")) | .[0].points | length) == 1 and (.data.rows | map(select(.id == "files-my-disk")) | .[0].points | length) == 1' >/dev/null || fail 'the timeline keeps machines and files apart'

# ---- a changed passphrase: the old one stops working ----
echo 'a completely new one' > "$tmp/pass2"; a backup machine setup --passphrase-file="$tmp/pass2" --yes >/dev/null || fail 'change the passphrase'
! R snapshots >/dev/null 2>&1 || fail 'the old passphrase still opens it'
a backup machine setup --passphrase-file="$tmp/pass" --yes >/dev/null && R snapshots >/dev/null || fail 'change it back'
a backup machine list >/dev/null || fail 'the daily save still has its password'

# ---- one file, some parts, and going on after a stop: a third computer, at the same time as the second one ----
(
a backup machine now --to="$tmp/all.bxos" --passphrase-file="$tmp/pass" --yes >/dev/null || fail 'save into a file'
[[ "$(stat -c %a "$tmp/all.bxos")" == 600 && "$(code a backup machine now --to="$tmp/all.bxos" --passphrase-file="$tmp/pass" --yes)" == 4 ]] || fail 'the file is private and is never replaced'
! grep -qa 'top secret\|sunset' "$tmp/all.bxos" || fail 'the file is not encrypted'
C="$tmp/home/cleo"; mkdir -p "$C"; printf 'git\n' > "$tmp/packages-c"; c_() { as "$C" c "$binary" "$@"; }
c_ backup machine restore --from="$tmp/all.bxos" --passphrase-file="$tmp/pass" --only=themes,keys --yes >/dev/null || fail 'restore two parts from a file'
[[ -f "$C/.config/bxos/themes/sunset/colors.toml" && ! -e "$C/.bashrc" && ! -e "$C/.local/share/bxos/wallpapers" ]] || fail 'only the parts that were asked for'
[[ "$(code c_ backup machine restore --continue --yes)" == 4 ]] || fail 'nothing to go on with'
[[ "$(code c_ backup machine restore --from="$tmp/value" --passphrase-file="$tmp/pass")" == 4 ]] || fail 'a file that is no backup'
# stopped in the middle: the steps that were done stay done
c_ backup machine restore --from="$DISK" --passphrase-file="$tmp/pass" --only=settings,wallpapers,keys --yes >/dev/null
state="$C/.local/state/bxos/machine-restore/state.json"; jq '.steps |= map(if .id == "keys" then .status = "running" else . end)' "$state" > "$tmp/s"; cp "$tmp/s" "$state"; echo changed > "$C/.bashrc"
rm -rf "$C/.local/share/bxos/secrets"
c_ backup machine --json | jq -e '.data.restore.unfinished' >/dev/null || fail 'a stopped restore shows'
c_ backup machine restore --continue --passphrase-file="$tmp/pass" --yes >/dev/null || fail 'go on'
c_ secrets get DEMO_API_KEY --show | grep -q 'top secret' && [[ "$(cat "$C/.bashrc")" == changed ]] || fail 'it did only what was left'
) & third=$!

# ---- the computer of luis: nothing but a passphrase ----
echo 'mine, keep me' > "$B/.bashrc"; mkdir -p "$B/Documents"; echo 'another report' > "$B/Documents/report.txt"
[[ "$(code b backup machine restore --from="$DISK" --passphrase-file="$tmp/wrong")" == 4 ]] || fail 'a wrong passphrase'
b backup machine list --from="$DISK" --passphrase-file="$tmp/pass" --json | jq -e '.data.backups | length == 1' >/dev/null || fail 'list with the passphrase'
set +e; b backup machine restore --from="$DISK" --passphrase-file="$tmp/pass" --files > "$tmp/plan"; c=$?; set -e
[[ $c == 2 ]] && grep -q 'nvidia-dkms' "$tmp/plan" && grep -q 'clock' "$tmp/plan" && grep -q 'both are kept' "$tmp/plan" && [[ "$(cat "$B/.bashrc")" == 'mine, keep me' ]] || fail "the plan: $(cat "$tmp/plan")"
set +e; b backup machine restore --from="$DISK" --passphrase-file="$tmp/pass" --files --yes > "$tmp/out" 2>&1; c=$?; set -e
[[ $c == 0 ]] || fail "restore ($c): $(cat "$tmp/out")"
same() { cmp -s "$A/$1" "$B/$1" || fail "not brought back: $1. $(cat "$tmp/out")"; }
for file in .bashrc .config/hypr/hyprland.conf .config/nvim/init.vim .config/bxos/themes/sunset/colors.toml .local/share/bxos/wallpapers/sea.png .local/state/bxos/plugins/storage/clock/values.json .config/bxos/plugins/clock.json work/mine/plugin.json Pictures/cat.jpg .ssh/id_test Music/song.ogg "Documents/taxes [2026]/a.txt"; do same "$file"; done
grep -qF "$B/.local/share/bxos/wallpapers/sea.png" "$B/.config/bxos/look.json" && ! grep -qF "$A" "$B/.config/bxos/look.json" || fail 'the home folder of the other user stayed in a file'
[[ ! -e "$B/.config/bxos/display.json" && ! -e "$B/Documents/old" ]] || fail 'something came that was not saved'
[[ "$(cat "$B/Documents/report.txt")" == 'another report' && "$(ls "$B/Documents" | grep -c '^report (20..-..-..).txt$')" == 1 ]] || fail "both files are kept: $(ls "$B/Documents")"
b secrets get DEMO_API_KEY --show | grep -q 'top secret' || fail 'the keys'
[[ "$(cat "$tmp/dconf-a")" == "$(cat "$tmp/dconf-b")" ]] || fail 'the settings of GTK apps'
for package in firefox btop spotify; do grep -qx "$package" "$tmp/packages-b" || fail "not installed: $package"; done
! grep -qx nvidia-dkms "$tmp/packages-b" || fail 'a driver of the other computer was installed'
grep -qx org.gimp.GIMP "$tmp/packages-b.flatpak" || fail 'Flatpak apps'
grep -q 'gone-aur' "$tmp/out" && grep -q 'retired: it is not in the repositories' "$tmp/out" && grep -q '  clock: ' "$tmp/out" || fail "what did not come back is listed: $(cat "$tmp/out")"
grep -q 'self refresh all --yes' "$LOG" || fail 'the desktop was not told'
b backup machine --json | jq -e '.data.ready and .data.place == "my-disk" and .data.last_epoch == 0 and .data.restore.known and (.data.restore.unfinished | not)' >/dev/null || fail 'the other computer goes on saving to the same place'
[[ ! -e "$B/.local/state/bxos/machine-restore/work" && ! -e "$B/.local/state/bxos/machine-restore/files" ]] || fail 'the copy stayed behind'
# the third computer is done with the place first
wait "$third" || exit 1
b backup machine now --yes >/dev/null || fail 'the new computer saves to the place without a passphrase'

# ---- undo ----
undo="$(b backup machine --json | jq -r .data.restore.undo)"; b backup config restore "$undo" --yes >/dev/null; [[ "$(cat "$B/.bashrc")" == 'mine, keep me' ]] || fail 'undo'

# ---- a place that is gone: told once a day, never lost ----
mv "$DISK" "$tmp/away"; f="$A/.config/bxos/backup.json"; jq '.machine.run.ok = 1' "$f" > "$tmp/s"; cp "$tmp/s" "$f"; : > "$LOG"
[[ "$(code a backup machine now --scheduled --yes)" == 6 && "$(code a backup machine now --scheduled --yes)" == 6 ]] || fail 'a failed save exits 6'
[[ "$(grep -c '^notify Your machine was not saved' "$LOG")" == 1 ]] || fail "told once: $(cat "$LOG")"
a backup status --json | jq -e '.data.rows | map(select(.id == "machine")) | .[0].health == "warn"' >/dev/null || fail 'the status warns'
echo 'backup-machine-test: ok'
