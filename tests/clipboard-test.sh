#!/usr/bin/env bash
# `bxrig clipboard list|show|copy`: cliphist and wl-copy are stubs. Usage: clipboard-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export BXRIG_BASE_URL=http://127.0.0.1:9
mkdir -p "$tmp/bin" "$tmp/home"
stub_id
printf '12\tgit commit -m "fix"\n11\t[[ binary data 12 KiB png 800x600 ]]\n10\thttps://example.com/docs\n' > "$tmp/history"
cat > "$tmp/bin/cliphist" <<STUB
#!/usr/bin/env bash
case "\$1" in
	list) cat "$tmp/history" ;;
	delete) l="\$(cat)"; id="\${l%%$'\t'*}"; grep -vP "^\${id}\t" "$tmp/history" > "$tmp/h2"; mv "$tmp/h2" "$tmp/history" ;;
	decode) id="\$(cat)"; id="\$(printf %s "\$id" | tr -d '[:space:]')"; grep -P "^\${id}\t" "$tmp/history" | cut -f2- ;;
esac
STUB
chmod +x "$tmp/bin/cliphist"
stub wl-copy 'cat > "'"$tmp"'/copied"'
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$@"; }
c() { run "$binary" clipboard "$@" --json 2>/dev/null; }
c list | jq -e '.data.entries | length == 3 and .[0].id == "12" and .[0].kind == "code" and .[1].kind == "image"' >/dev/null || fail 'list rows, newest first, image kind'
c list docs | jq -e '.data.entries | length == 1 and .[0].id == "10"' >/dev/null || fail 'list filters by words'
c list image | jq -e '.data.entries | length == 1 and .[0].id == "11"' >/dev/null || fail 'images match the word image'
c list --limit=2 | jq -e '.data.entries | length == 2' >/dev/null || fail 'limit'
c show 12 | jq -e '.data.kind == "text" and (.data.text | contains("git commit"))' >/dev/null || fail 'show text'
c show 11 | jq -e '.data.kind == "image" and (.data.details | contains("png"))' >/dev/null || fail 'show image details'
[[ "$(run "$binary" clipboard show 99 >/dev/null 2>&1; echo $?)" == 4 ]] || fail 'unknown id exits 4'
[[ "$(run "$binary" clipboard show abc >/dev/null 2>&1; echo $?)" == 2 ]] || fail 'bad id exits 2'
c copy 10 | jq -e '.data.copied == true' >/dev/null || fail 'copy'
grep -q 'https://example.com/docs' "$tmp/copied" || fail 'wl-copy got the entry'
c list | jq -e '.data.entries as $e | ($e | map(select(.id=="10"))[0].kind == "link") and $e[0].kind == "code"' >/dev/null || fail 'kinds: link and code'
c list | jq -e '.data.entries | map(select(.id=="11"))[0] | .size == 12288 and (.thumb | endswith("clip/11.img"))' >/dev/null || fail 'image size in bytes and cached thumb'
[[ -f "$tmp/home/.cache/bxrig/clip/11.img" ]] || fail 'thumb file written'
c pin 10 | jq -e '.data.pinned == true' >/dev/null || fail 'pin'
c list | jq -e '.data.entries[0].id == "10" and .data.entries[0].pinned == true' >/dev/null || fail 'pinned first'
c pin 10 | jq -e '.data.pinned == false' >/dev/null || fail 'pin flips'
c pin 10 on >/dev/null; c pin 10 off | jq -e '.data.pinned == false' >/dev/null || fail 'pin on then off'
[[ "$(run "$binary" clipboard pin 99 >/dev/null 2>&1; echo $?)" == 4 ]] || fail 'pin unknown id exits 4'
[[ "$(run "$binary" clipboard delete 12 >/dev/null 2>&1; echo $?)" == 2 ]] || fail 'delete without --yes is a plan (exit 2)'
c delete 12 --yes | jq -e '.data.deleted == true' >/dev/null || fail 'delete'
c list | jq -e '.data.entries | length == 2 and all(.id != "12")' >/dev/null || fail 'deleted entry is gone'
c save 10 "$tmp/out.txt" | jq -e '.data.file != null' >/dev/null || fail 'save'
grep -q 'https://example.com/docs' "$tmp/out.txt" || fail 'save wrote the entry'
[[ "$(run "$binary" clipboard save 10 "$tmp/nodir/x" >/dev/null 2>&1; echo $?)" == 4 ]] || fail 'save into a missing folder exits 4'
c save 10 | jq -e '.data.file | endswith("Downloads/clipboard-10.txt")' >/dev/null || fail 'save without a file goes to Downloads'
[[ -f "$tmp/home/Downloads/clipboard-10.txt" ]] || fail 'the Downloads file exists'
c save 11 | jq -e '.data.file | endswith("Downloads/clipboard-11.png")' >/dev/null || fail 'an image keeps its format as the extension'
echo "clipboard tests passed"
