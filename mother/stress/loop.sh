#!/usr/bin/env bash
# Runs loop.scd and joins the output of that one SuperCollider to its own input. It is the client that wasn't there before, so the live one is left alone.
cd "$(dirname "$0")"; list() { aconnect -l | sed -n "s/^client \([0-9]*\): 'SuperCollider'.*/\1/p" | sort; }
before=$(list); ./run loop.scd > /tmp/sg-loop.txt &
for i in $(seq 20); do sleep 0.4; id=$(comm -13 <(echo "$before") <(list) | head -1); [ -n "$id" ] && break; done
sleep 0.3; [ -n "$id" ] && aconnect "$id:1" "$id:0" && echo "joined $id"
wait; cat /tmp/sg-loop.txt; rm /tmp/sg-loop.txt
