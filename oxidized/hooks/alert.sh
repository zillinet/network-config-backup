#!/bin/bash
# Sends one alert by webhook, email or both. Settings: ../alerts.env
#   As an Oxidized hook: no arguments, the details arrive in OX_* variables.
#   By hand or from another script: alert.sh "message"
# shellcheck disable=SC2016 # $m is a jq variable
set -u -o pipefail

base=$(cd "$(dirname "$0")/.." && pwd)
WEBHOOK_URL='' WEBHOOK_FORMAT='slack' EMAIL_TO='' EMAIL_FROM=''
# shellcheck source=/dev/null
[ -r "$base/alerts.env" ] && . "$base/alerts.env"

if [ $# -gt 0 ]; then
  message=$*
else
  message="Config backup failed: ${OX_NODE_NAME:-unknown device} (${OX_NODE_IP:-no address}), ${OX_JOB_STATUS:-unknown status}. ${OX_ERR_REASON:-No reason given.}"
fi

if [ -z "$WEBHOOK_URL" ] && [ -z "$EMAIL_TO" ]; then
  echo "alert.sh: nowhere to send alerts, fill in alerts.env. Message was: $message" >&2
  exit 1
fi

failed=0

if [ -n "$WEBHOOK_URL" ]; then
  case $WEBHOOK_FORMAT in
    slack) body=$(jq -n --arg m "$message" '{text: $m}') ;;
    discord) body=$(jq -n --arg m "$message" '{content: $m[0:1900]}') ;;
    teams)
      body=$(jq -n --arg m "$message" '{type: "message", attachments: [{
        contentType: "application/vnd.microsoft.card.adaptive",
        content: {type: "AdaptiveCard", version: "1.4", body: [{type: "TextBlock", text: $m, wrap: true}]}}]}')
      ;;
    *)
      echo "alert.sh: WEBHOOK_FORMAT must be slack, teams or discord, not '$WEBHOOK_FORMAT'" >&2
      exit 1
      ;;
  esac
  curl -fsS -m 15 -o /dev/null -H 'Content-Type: application/json' -d "$body" "$WEBHOOK_URL" || {
    echo "alert.sh: the webhook did not accept the alert" >&2
    failed=1
  }
fi

if [ -n "$EMAIL_TO" ]; then
  printf 'From: %s\nTo: %s\nSubject: Network config backup alert\nContent-Type: text/plain; charset=utf-8\n\n%s\n' \
    "$EMAIL_FROM" "$EMAIL_TO" "$message" |
    msmtp --file="$base/msmtprc" --from="$EMAIL_FROM" "$EMAIL_TO" || {
    echo "alert.sh: the email was not sent" >&2
    failed=1
  }
fi

exit $failed
