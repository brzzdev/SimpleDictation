#!/bin/zsh
# probe.sh <log name> <probe arguments…>: runs the probe as its own app, so macOS asks it for permission and not the terminal.
cd "${0:h}"; mkdir -p logs
log=$PWD/logs/$1.jsonl; shift; : > "$log"
open -n -W -g --stdout "$log" --stderr "$log" build/${PROBE:-PauseProbe}.app --args "$@"
