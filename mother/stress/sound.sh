#!/usr/bin/env bash
# TRACK=9 CC=10 sound.sh: records the SEQTRAK's USB sound while sound.scd runs, and prints how every step sounded.
export PIPEWIRE_RUNTIME_DIR=/run/jambox-audio; d=$(mktemp -d); here=$(dirname "$0"); t0=$(date +%s.%N)
timeout -s INT "${SECONDS_TO_RECORD:-42}" pw-record --target seqtrak-capture --rate 48000 --channels 2 --format s16 "$d/a.wav" & sleep 0.5
LIMIT=60 "$here/run" sound.scd > "$d/s.txt"; wait
echo "== track $TRACK CC $CC"; grep -v STEP "$d/s.txt"; python3 "$here/sound.py" "$d/a.wav" "$t0" "$d/s.txt"; rm -r "$d"
