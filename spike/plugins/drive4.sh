. /spike/env; N() { L=$(wc -l < /spike/noctalia.log); }; R() { echo "== $1"; tail -n +$((L+1)) /spike/noctalia.log | grep -E "SPIKE|rror" | sed 's/.*SPIKE/ /' | cut -c1-160; }
N; noctalia msg panel-open bxos-plugin/weather:details; sleep .8; R open
for d in 80 5; do N; wtype -d $d munich; sleep .5; R "typing $d ms"; wtype -k BackSpace -k BackSpace -k BackSpace -k BackSpace -k BackSpace -k BackSpace; sleep .4; done
N; noctalia msg plugin bxos-plugin/weather:details all live >/dev/null 2>&1; sleep .2; wtype -d 80 zurich; sleep 2.3; R "typing during live updates" | sort | uniq -c | sort -rn | grep -vE "live total=[2-5] "; grim /spike/typed-$1.png
for n in 150 400; do N; noctalia msg plugin bxos-plugin/weather:details all many $n >/dev/null 2>&1; sleep .6; R "$n rows"; done
