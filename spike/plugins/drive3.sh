. /spike/env; N() { L=$(wc -l < /spike/noctalia.log); }; R() { echo "== $1"; tail -n +$((L+1)) /spike/noctalia.log | grep -E "SPIKE|rror" | sed 's/.*SPIKE/ /' | cut -c1-160; }
emit() { printf '%s\n' "$1" | nc -NU /spike/run/events.sock >/dev/null; }
N; { sleep .4; echo 1115 17; sleep .8; for i in 1 2 3 4 5; do echo 640 628; done; sleep .3; } | stdbuf -o0 cat | ./ptr; R "open and click"
N; wtype -d 80 munich; sleep .4; R typing
N; emit '{"op":"emit","event":{"kind":"usb.added","text":"SanDisk Ultra","source":"udev"}}'; sleep .4; R "usb event"
N; noctalia msg plugin bxos-plugin/weather:details all live >/dev/null 2>&1; sleep 2.8; R live | sort | uniq -c | sort -rn | head -12
grim /spike/live-$1.png
