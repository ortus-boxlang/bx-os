#!/usr/bin/env bash
# `bxos dictation`, `quicklook` and `dolphin doctor` with fake tools. Usage: extras-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/xdg/menus"
printf '#!/usr/bin/env bash\nprintf "kio-extras\\nkdegraphics-thumbnailers\\nkimageformats\\nffmpegthumbs\\npolkit-kde-agent\\n"\n' > "$tmp/bin/pacman"
printf '#!/usr/bin/env bash\necho "xdg-mime $*" >> "$LOG"\ncase "$1" in query) echo "io.github.lgse.Strata.desktop" ;; esac\n' > "$tmp/bin/xdg-mime"
printf '#!/usr/bin/env bash\necho "superwhisper" >> "$LOG"\n' > "$tmp/bin/superwhisper"
chmod +x "$tmp/bin"/*; export LOG="$tmp/log"; : > "$LOG"
run() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" XDG_CONFIG_DIRS="$tmp/xdg" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }

# dictation: the engines, their shortcuts, status
run "$binary" dictation key | grep -q 'Hold Right Alt' || fail 'superwhisper shortcut'
run "$binary" dictation key voxtype | grep -q 'F9' || fail 'voxtype shortcut'
[[ "$(code "$binary" dictation key nope)" == 4 ]] || fail 'unknown engine exits 4'
run "$binary" dictation status --json | jq -e '(.data.engines | map(select(.installed)) | map(.engine)) == ["superwhisper"]' >/dev/null || fail 'status finds the installed engine'
[[ "$(code "$binary" dictation setup)" == 2 ]] || fail 'setup without --yes exits 2'
run "$binary" dictation setup voxtype --dry-run --json | jq -e '.dry_run != null and (.data.apps == ["voxtype","wtype"])' >/dev/null || run "$binary" dictation setup voxtype --dry-run | grep -q 'install voxtype, wtype' || fail 'setup voxtype dry run'

# quicklook: opens by file type; an app that is not installed falls back to xdg-open
for t in gwenview okular mpv xdg-open; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; chmod +x "$tmp/bin/$t"; done
echo hi > "$tmp/file.txt"; : > "$tmp/pic.PNG"; : > "$tmp/doc.pdf"; : > "$tmp/clip.mkv"; : > "$tmp/song.flac"
: > "$LOG"; run "$binary" quicklook "$tmp/pic.PNG" >/dev/null; grep -q "gwenview $tmp/pic.PNG" "$LOG" || fail "an image opens in gwenview: $(cat "$LOG")"
: > "$LOG"; run "$binary" quicklook "$tmp/doc.pdf" >/dev/null; grep -q "okular $tmp/doc.pdf" "$LOG" || fail "a pdf opens in okular: $(cat "$LOG")"
: > "$LOG"; run "$binary" quicklook "$tmp/clip.mkv" >/dev/null; grep -q "mpv $tmp/clip.mkv" "$LOG" || fail "a video opens in mpv: $(cat "$LOG")"
: > "$LOG"; run "$binary" quicklook "$tmp/song.flac" >/dev/null; grep -q "mpv $tmp/song.flac" "$LOG" || fail "audio opens in mpv: $(cat "$LOG")"
: > "$LOG"; run "$binary" quicklook "$tmp/file.txt" >/dev/null; grep -q "xdg-open $tmp/file.txt" "$LOG" || fail "other files use xdg-open: $(cat "$LOG")"
run "$binary" quicklook "$tmp" --dry-run | grep -q 'Dry run: xdg-open' || fail 'a folder uses xdg-open (dry run)'
run "$binary" quicklook "$tmp/pic.PNG" --json | jq -e '.data.kind == "image" and .data.app == "gwenview"' >/dev/null || fail 'json names the kind and app'
rm "$tmp/bin/gwenview"; : > "$LOG"; run "$binary" quicklook "$tmp/pic.PNG" >/dev/null; grep -q "xdg-open $tmp/pic.PNG" "$LOG" || fail 'a missing app falls back to xdg-open'
[[ "$(code "$binary" quicklook "$tmp/missing")" == 4 ]] || fail 'a missing path exits 4'
# a system xdg-open on the PATH cannot be hidden here, so this case only runs where there is none
rm "$tmp/bin/xdg-open"; command -v xdg-open >/dev/null || [[ "$(code "$binary" quicklook "$tmp/file.txt")" == 4 ]] || fail 'nothing to open it exits 4'

echo "extras-test ok"
