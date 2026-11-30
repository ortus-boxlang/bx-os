#!/usr/bin/env bash
# `bxrig dictation`, `quicklook` and `dolphin doctor` with fake tools. Usage: extras-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/xdg/menus"
printf '#!/usr/bin/env bash\nprintf "kio-extras\\nkdegraphics-thumbnailers\\nkimageformats\\nffmpegthumbs\\npolkit-kde-agent\\n"\n' > "$tmp/bin/pacman"
printf '#!/usr/bin/env bash\necho "xdg-mime $*" >> "$LOG"\ncase "$1" in query) echo "io.github.lgse.Strata.desktop" ;; esac\n' > "$tmp/bin/xdg-mime"
printf '#!/usr/bin/env bash\necho "superwhisper" >> "$LOG"\n' > "$tmp/bin/superwhisper"
chmod +x "$tmp/bin"/*; export LOG="$tmp/log"; : > "$LOG"
run() { env HOME="$tmp/home" BXRIG_CONFIG_HOME="$tmp/cfg" XDG_CONFIG_DIRS="$tmp/xdg" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }

# dictation: the engines, their shortcuts, status
run "$binary" dictation key | grep -q 'Hold Right Alt' || fail 'superwhisper shortcut'
run "$binary" dictation key voxtype | grep -q 'F9' || fail 'voxtype shortcut'
[[ "$(code "$binary" dictation key nope)" == 4 ]] || fail 'unknown engine exits 4'
run "$binary" dictation status --json | jq -e '(.data.engines | map(select(.installed)) | map(.engine)) == ["superwhisper"]' >/dev/null || fail 'status finds the installed engine'
[[ "$(code "$binary" dictation setup)" == 2 ]] || fail 'setup without --yes exits 2'
run "$binary" dictation setup voxtype --dry-run --json | jq -e '.dry_run != null and (.data.apps == ["voxtype","wtype"])' >/dev/null || run "$binary" dictation setup voxtype --dry-run | grep -q 'install voxtype, wtype' || fail 'setup voxtype dry run'

# quicklook
printf '#!/usr/bin/env bash\necho "kiview $*" >> "$LOG"\n' > "$tmp/bin/kiview"; chmod +x "$tmp/bin/kiview"
echo hi > "$tmp/file.txt"
run "$binary" quicklook "$tmp/file.txt" >/dev/null; grep -q "kiview -s $tmp/file.txt" "$LOG" || fail "kiview -s was not run: $(cat "$LOG")"
run "$binary" quicklook "$tmp" --dry-run | grep -q 'Dry run: kiview -s' || fail 'dry run'
[[ "$(code "$binary" quicklook "$tmp/missing")" == 4 ]] || fail 'a missing path exits 4'
rm "$tmp/bin/kiview"; [[ "$(code "$binary" quicklook "$tmp/file.txt")" == 4 ]] || fail 'no kiview exits 4'

echo "extras-test ok"
