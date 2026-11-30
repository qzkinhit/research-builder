#!/usr/bin/env bash
# One parallel lane of the productivity model. Usage: loop_lane.sh <lane> <key alias>
# ensure.sh starts it. Each round is a fresh CLI session that reads its prompt from standard input, so the prompt
# never appears in the process list. The loop holds an exclusive lock, so a second copy exits at once.
# touch $D/STOP_<lane> ends this lane between rounds, touch $D/STOP ends every loop. Replace every <...> below before use.
set -u
set +x
umask 077
is_name() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; }
[ $# -eq 2 ] && is_name "$1" && is_name "$2" || { echo "usage: loop_lane.sh <lane> <key alias>" >&2; exit 2; }
LANE="$1"; KEY_ALIAS="$2"
ROOT="<server project path>"                     # the CLI session works in the project root
AGENT="$ROOT/<agent dir>"                        # task book, STATUS, checkpoint, lanes/ and cli/ live here
D="$AGENT/cli"
KEY_FILE="$HOME/.config/<project>/$KEY_ALIAS.key"   # outside the workspace, mode 600, the key alone
PROMPT_FILE="$D/lane_prompt_$LANE.txt"            # a copy of lane_prompt.txt with LANE replaced
CLI_BIN="<absolute path of the CLI>"             # a version verified to read the prompt from stdin with CLI_ARGS
CLI_ARGS=(exec -)
CLI_KEY_ENV="<name of the variable the CLI reads its key from>"
ROUND_TIMEOUT=4h                                 # GNU timeout, the session is killed 30 s after this
IDLE_SECONDS=600                                 # a successful round shorter than this counts as waiting for jobs
IDLE_SLEEP=1200                                  # pause after such a round instead of restarting at once
mkdir -p -- "$D/logs" "$AGENT/lanes/$LANE" || exit 1
exec 9>> "$D/lane_$LANE.lock" || exit 1
flock -n 9 || exit 0
LOG="$D/lane_$LANE.log"
say() { echo "$(date "+%F %T") $*" >> "$LOG"; }
stopped() { [ -f "$D/STOP" ] || [ -f "$D/STOP_$LANE" ]; }
pause() { local left=$1; while [ "$left" -gt 0 ] && ! stopped; do sleep 5 9>&-; left=$((left - 5)); done; }
echo $$ > "$D/lane_$LANE.pid"
say "lane $LANE started, pid $$, key alias $KEY_ALIAS"
fails=0; round=0
while ! stopped; do
  round=$((round + 1))
  out="$D/logs/lane_${LANE}_round_$(date +%m%d_%H%M%S).log"
  start=$(date +%s)
  ( cd -- "$ROOT" || exit 78
    [ -s "$PROMPT_FILE" ] && [ -s "$KEY_FILE" ] || exit 78
    [[ $CLI_KEY_ENV =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || exit 78
    key=$(tr -d '[:space:]' < "$KEY_FILE"); [ -n "$key" ] || exit 78
    export "$CLI_KEY_ENV=$key" || exit 78
    exec timeout --kill-after=30s "$ROUND_TIMEOUT" "$CLI_BIN" "${CLI_ARGS[@]}" < "$PROMPT_FILE"
  ) 9>&- > "$out" 2>&1                           # 9>&-: the session and its children do not hold the lock
  rc=$?
  took=$(( $(date +%s) - start ))
  if [ "$rc" -eq 0 ]; then fails=0; else fails=$((fails + 1)); fi
  say "round $round end, exit $rc, ${took}s, consecutive failures $fails, log $out"
  [ "$rc" -eq 78 ] && { say "prompt, key or CLI settings missing, lane exits"; break; }
  if [ "$fails" -ge 6 ]; then say "six consecutive failures, waiting 30 min"; pause 1800; fails=0
  elif [ "$rc" -eq 0 ] && [ "$took" -lt "$IDLE_SECONDS" ]; then pause "$IDLE_SLEEP"
  else pause 120; fi
done
say "lane $LANE exits"
