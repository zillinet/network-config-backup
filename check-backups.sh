#!/bin/bash
# Checks that every device has a recent, successful backup, and sends an alert if not.
# Run it once a day from cron. It catches what the failure hook can't: Oxidized itself being down.
#   check-backups.sh [max age in hours, default 26]
# Exit codes: 0 all fine, 1 a device needs attention, 2 Oxidized did not answer.
set -uo pipefail
cd "$(dirname "$0")" || exit 2

max_hours=${1:-26}
[[ $max_hours =~ ^[0-9]+$ ]] || { echo "Usage: $0 [max age in hours]" >&2; exit 2; }

compose=(docker compose)
in_box=("${compose[@]}" exec -T -u oxidized oxidized)
home=/home/oxidized/.config/oxidized

alert() {
  echo "$1"
  # A one-off container still sends the alert when Oxidized is not running.
  "${in_box[@]}" "$home/hooks/alert.sh" "$1" 2>/dev/null ||
    "${compose[@]}" run --rm -T --no-deps --entrypoint "$home/hooks/alert.sh" oxidized "$1" ||
    echo "The alert could not be sent. Check oxidized/alerts.env." >&2
}

if ! nodes=$("${in_box[@]}" curl -fsS -m 15 http://127.0.0.1:8888/nodes.json 2>/dev/null); then
  alert "Config backup check: Oxidized is not answering on $(hostname), so nothing is being backed up."
  exit 2
fi

# shellcheck disable=SC2016 # $max is a jq variable
problems=$("${in_box[@]}" jq -r --argjson max "$max_hours" '
  if length == 0 then "no devices are loaded"
  else .[] |
    if .last == null then "\(.name): no backup has finished since Oxidized started"
    elif .last.status != "success" then "\(.name): last attempt ended in \(.last.status)"
    elif (now - (.last.end | sub(" UTC$"; "") | strptime("%Y-%m-%d %H:%M:%S") | mktime)) > $max * 3600
      then "\(.name): last backup was \(.last.end)"
    else empty end
  end' <<<"$nodes") || {
  alert "Config backup check: could not read the device list from Oxidized on $(hostname)."
  exit 2
}

if [ -n "$problems" ]; then
  alert "Config backup check found problems:
$problems"
  exit 1
fi

echo "Every device has a backup from the last $max_hours hours."
# shellcheck disable=SC2016 # expands inside the container
"${in_box[@]}" bash -c '. "$0"; [ -z "${HEARTBEAT_URL:-}" ] || curl -fsS -m 15 -o /dev/null "$HEARTBEAT_URL"' "$home/alerts.env" ||
  echo "The heartbeat address did not answer." >&2
