#!/bin/zsh
# trial.sh <name> <seconds> [pause|play]:<bundle id>…: watches every playing app's level while sending one command every 2.5 s, the first after 2 s.
cd "${0:h}"; name=$1; hold=$2; shift 2
(./probe.sh $name-levels run --mode observe --any-input --hold $hold --after 0.1 --before 0.2 >/dev/null 2>&1 &)
sleep 2; logs=(); i=0
for c in "$@"; do i=$((i+1)); echo "  before $c → $(osascript -l JavaScript nowplaying.js 2>&1)"; ./probe.sh $name-$i send --command ${c%%:*} --to ${c#*:}; logs+=(logs/$name-$i.jsonl); sleep 2; done
sleep 1; while pgrep -x PauseProbe >/dev/null; do sleep 0.3; done
echo "== $name"; ./states.py logs/$name-levels.jsonl $logs
