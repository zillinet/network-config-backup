#!/bin/bash
# Backs up one device straight away, for example after a planned change.
#   backup-now.sh <device>
set -euo pipefail
cd "$(dirname "$0")"

device=${1:?Usage: backup-now.sh <device>}
[[ $device =~ ^[A-Za-z0-9._-]+$ ]] || { echo "Device names use letters, numbers, dots, dashes and underscores." >&2; exit 2; }

box=(docker compose exec -T -u oxidized oxidized)
nodes() { "${box[@]}" curl -fsS http://127.0.0.1:8888/nodes.json; }
# End time and status of the last backup. Empty while one is queued: Oxidized clears the old result first.
last() {
  # shellcheck disable=SC2016 # $d is a jq variable
  nodes | "${box[@]}" jq -r --arg d "$device" '.[] | select(.name == $d) | .last // empty | "\(.end) \(.status)"'
}

# shellcheck disable=SC2016 # $d is a jq variable
nodes | "${box[@]}" jq -e --arg d "$device" 'any(.[]; .name == $d)' >/dev/null ||
  { echo "$device is not in router.db, or Oxidized has not been restarted since it was added." >&2; exit 2; }

before=$(last)
"${box[@]}" curl -fsS -o /dev/null "http://127.0.0.1:8888/node/next/$device"

for _ in $(seq 60); do
  sleep 2
  now=$(last)
  if [ -n "$now" ] && [ "$now" != "$before" ]; then
    status=${now##* }
    echo "$device: $status"
    [ "$status" = success ]
    exit
  fi
done
echo "$device: still running after two minutes, see docker compose logs" >&2
exit 1
