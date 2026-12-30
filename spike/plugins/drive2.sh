. /spike/env; L0=$(wc -l < /spike/noctalia.log)
{ sleep .5; echo 1115 17; sleep 1; for i in 1 2 3 4 5 6; do echo 640 628; done; echo 816 281; sleep 1.5; } | stdbuf -o0 cat | /spike/ptr & sleep 5.2; grim /spike/c2.png; wait
tail -n +$L0 /spike/noctalia.log | grep SPIKE | sed 's/.*SPIKE/ /'
