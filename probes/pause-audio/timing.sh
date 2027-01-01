#!/bin/zsh
# timing.sh <label> <reps> <mode>…: repeats one pretend Dictation per mode and prints when the loopback went quiet and came back.
cd "${0:h}"; label=$1; reps=$2; shift 2
for mode in "$@"; do for n in {1..$reps}; do
  ./probe.sh t-$label-$mode-$n run --mode $mode --before 0.6 --hold 1.2 --after 1.2 --ear --ear-device BlackHole
done; echo "$label $mode: $(./analyse.py logs/t-$label-$mode-*.jsonl | /usr/bin/grep -A1 '  ear:' | /usr/bin/grep -o 'quiet at.*\|never went quiet' | tr '\n' ';')"; done
