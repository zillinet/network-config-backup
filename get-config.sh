#!/bin/bash
# Reads saved configs. Nothing is changed on the device.
#   get-config.sh <device>               the latest config
#   get-config.sh <device> <date>        the config as it was at that time (UTC), e.g. "2027-01-15 18:00"
#   get-config.sh <device> --history     every saved version
#   get-config.sh <device> --diff        what the latest change was
set -euo pipefail
cd "$(dirname "$0")"

device=${1:?Usage: get-config.sh <device> [date | --history | --diff]}
box=(docker compose exec -T -u oxidized -e TZ=UTC oxidized git --git-dir=/home/oxidized/.config/oxidized/configs.git)

case ${2:-} in
  '') "${box[@]}" show "HEAD:$device" ;;
  --history) "${box[@]}" log --date=iso-local --format='%h  %ad  %s' -- "$device" ;;
  --diff) "${box[@]}" log -1 -p --date=iso-local --format='%h  %ad' -- "$device" ;;
  -*) echo "Unknown option: $2" >&2; exit 2 ;;
  *)
    when=$2
    # Git reads a bare date as that day at the current time, so make it the end of the day.
    [[ $when =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && when="$when 23:59:59"
    commit=$("${box[@]}" rev-list -1 --before="$when" HEAD -- "$device")
    [ -n "$commit" ] || { echo "No backup of $device from $when or earlier." >&2; exit 1; }
    "${box[@]}" show "$commit:$device"
    ;;
esac
