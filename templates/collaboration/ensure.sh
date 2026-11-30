#!/usr/bin/env bash
# Watchdog. It makes its own log directory, so cron needs no redirection, for example
#   */5 * * * * /bin/bash <server project path>/<agent dir>/cli/ensure.sh
#   @reboot /bin/bash <server project path>/<agent dir>/cli/ensure.sh
# It validates the whole configuration first, then asks each loop to start unless a STOP file exists. A loop that
# finds its lock held exits at once, so repeated or overlapping runs never start a second copy.
set -u
set +x
umask 077
export PATH="<directory of the CLI>:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"
D="<server project path>/<agent dir>/cli"
mkdir -p -- "$D/logs" || exit 1
exec >> "$D/logs/ensure.log" 2>&1

# Key aliases only, never keys. ACCOUNT maps every alias to the API account it bills, CAP is the per-account limit
# on concurrent sessions. Every session counts, the main loop included. The example uses two accounts with a limit
# of two: the main loop on account 1, two lanes on account 2.
MAIN_KEY="alias1"
LANES=("laneA:alias2" "laneB:alias2")
declare -A ACCOUNT=([alias1]=account1 [alias2]=account2)
declare -A CAP=([account1]=2 [account2]=2)

is_name() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; }
declare -A used=() seen=()
count() {
  local a=${ACCOUNT[$1]-}
  [ -n "$a" ] || { echo "$(date '+%F %T') alias $1 has no account"; exit 2; }
  used[$a]=$(( ${used[$a]:-0} + 1 ))
  [ "${used[$a]}" -le "${CAP[$a]:-0}" ] || { echo "$(date '+%F %T') account $a over its limit"; exit 2; }
}
is_name "$MAIN_KEY" || { echo "$(date '+%F %T') bad main key alias"; exit 2; }
count "$MAIN_KEY"
for spec in "${LANES[@]}"; do
  [[ $spec == *:* ]] || { echo "$(date '+%F %T') bad lane entry $spec"; exit 2; }
  lane=${spec%%:*}; key=${spec#*:}
  is_name "$lane" && is_name "$key" || { echo "$(date '+%F %T') bad lane entry $spec"; exit 2; }
  [ -z "${seen[$lane]+x}" ] || { echo "$(date '+%F %T') duplicate lane $lane"; exit 2; }
  seen[$lane]=1
  count "$key"
done

launch() { nohup bash "$@" < /dev/null >> "$D/logs/launch.log" 2>&1 & }
[ -f "$D/STOP" ] || launch "$D/loop_main.sh" "$MAIN_KEY"
for spec in "${LANES[@]}"; do
  lane=${spec%%:*}; key=${spec#*:}
  [ -f "$D/STOP" ] || [ -f "$D/STOP_$lane" ] || launch "$D/loop_lane.sh" "$lane" "$key"
done
