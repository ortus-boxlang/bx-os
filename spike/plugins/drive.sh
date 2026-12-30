. /spike/env; P=bxos-plugin/weather
: > /spike/noctalia.mark; L0=$(wc -l < /spike/noctalia.log)
noctalia msg panel-open $P:details; sleep 1; grim /spike/b1.png
m() { swaymsg -q "seat seat0 cursor set $1 $2"; sleep .05; swaymsg -q "seat seat0 cursor press button1"; sleep .03; swaymsg -q "seat seat0 cursor release button1"; }
for i in 1 2 3 4 5 6 7 8; do m 640 628; sleep .25; done; grim /spike/b2.png
m 816 281; sleep .4; m 640 323; sleep .2
wtype -d 60 "miami"; sleep .4; grim /spike/b3.png
for w in xx; do wtype -k BackSpace -k BackSpace -k BackSpace -k BackSpace -k BackSpace; sleep .3; wtype -d 5 "san salvador"; done; sleep .6; grim /spike/b4.png
tail -n +$L0 /spike/noctalia.log | grep SPIKE | sed 's/.*SPIKE/ /'
