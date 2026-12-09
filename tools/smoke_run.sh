#!/usr/bin/env bash
# Smoke test: run the real game (bot playing, fast-forwarded) in both art styles and fail on any script error.
# usage: tools/smoke_run.sh [godot-binary]
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
status=0
for style in illustrated pencil; do
	out=$(TB_ART=$style TB_BOT=skilled TB_SPEED=6 timeout 300 "$GODOT" --headless --audio-driver Dummy --path . --quit-after 1800 2>&1)
	errs=$(echo "$out" | grep -cE "SCRIPT ERROR|Parse Error|Invalid (call|access|assignment)")
	echo "smoke[$style]: 1800 frames x6 speed, script errors: $errs"
	if [ "$errs" != "0" ]; then echo "$out" | grep -E "SCRIPT ERROR|Parse Error|Invalid" | sort | uniq -c | head -20; status=1; fi
done
exit $status
