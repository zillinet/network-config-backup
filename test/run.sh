#!/bin/bash
# Runs the whole kit against a pretend switch: backup, history, hidden secrets, alerts and old versions.
# Works in a temporary copy, so your own settings and backups are never touched. Needs Docker.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
passed=0

(cd "$repo" && git ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$work")
cd "$work"
export COMPOSE_FILE=docker-compose.yml:test/compose.test.yml WEB_PORT=18888

cleanup() {
  status=$?
  if [ $status -ne 0 ]; then
    echo "FAILED. Oxidized's log:"
    docker compose logs --tail 60 oxidized || true
    cat test-data/alerts.log 2>/dev/null || true
  fi
  docker compose down -v --remove-orphans >/dev/null 2>&1 || true
  # The backups belong to the container's user, so a container removes them.
  docker run --rm -v "$work:/work" --entrypoint sh oxidized/oxidized:1.0.0 -c 'rm -rf /work/oxidized /work/test-data' || true
  rm -rf "$work"
  exit $status
}
trap cleanup EXIT

ok() { passed=$((passed + 1)); echo "ok $passed - $1"; }
fail() { echo "not ok - $1"; exit 1; }
has() { grep -qF -- "$2" <<<"$1" || fail "$3 (missing: $2)"; ok "$3"; }
lacks() { ! grep -qF -- "$2" <<<"$1" || fail "$3 (found: $2)"; ok "$3"; }
wait_for() {
  for _ in $(seq 60); do
    if eval "$2" >/dev/null 2>&1; then ok "$1"; return; fi
    sleep 2
  done
  fail "$1 (timed out)"
}
code() { local rc=0; "$@" >/dev/null 2>&1 || rc=$?; echo $rc; }

# Settings, made the way the README says
./setup.sh >/dev/null
[ "$(stat -c %a oxidized/config)" = 600 ] || fail "live settings are readable by others"
ok "setup.sh makes private settings files"
[ "$(./setup.sh | grep -c '^kept')" = 5 ] || fail "setup.sh overwrites settings"
ok "setup.sh keeps settings that exist"
sed -i 's/^username: .*/username: backup/; s/^password: .*/password: test-login/; s/^timeout: .*/timeout: 5/' oxidized/config
echo 'core-sw-01;172.31.250.10;ios' >>oxidized/router.db
sed -i "s|^WEBHOOK_URL=.*|WEBHOOK_URL='http://172.31.250.10:8080/hook'|" oxidized/alerts.env
sed -i "s|^HEARTBEAT_URL=.*|HEARTBEAT_URL='http://172.31.250.10:8080/heartbeat'|" oxidized/alerts.env
sed -i "s|^EMAIL_TO=.*|EMAIL_TO='noc@example.com'|; s|^EMAIL_FROM=.*|EMAIL_FROM='backups@example.com'|" oxidized/alerts.env
printf 'account default\nhost 172.31.250.10\nport 25\n' >oxidized/msmtprc
mkdir test-data
cp test/running-config test-data/

docker compose up -d --build --quiet-pull

# First backup
wait_for "the first backup is saved" './get-config.sh core-sw-01'
config=$(./get-config.sh core-sw-01)
has "$(docker compose logs oxidized 2>&1)" 'core-sw-01' "the log shows the backup"
has "$config" 'description Uplink' "the backup holds the config"
lacks "$config" CANARY "no secret is saved"
has "$config" '<secret hidden>' "hidden secrets are marked"
[ "$(code ./check-secrets.sh)" = 0 ] || fail "check-secrets.sh reports a clean backup"
ok "check-secrets.sh passes a clean backup"
result=$(./check-backups.sh)
has "$result" 'Every device has a backup' "check-backups.sh passes when all is well"
has "$(cat test-data/alerts.log)" '/heartbeat' "the heartbeat is sent"
lacks "$(cat test-data/alerts.log)" '/hook' "no alert when all is well"

# A change
first=$(date -u '+%Y-%m-%d %H:%M:%S')
sleep 2
sed -i 's/description Uplink/description Uplink to dist-01/' test-data/running-config
has "$(./backup-now.sh core-sw-01)" 'core-sw-01: success' "backup-now.sh backs up on request"
has "$(./get-config.sh core-sw-01 --diff)" '+ description Uplink to dist-01' "the change shows as a diff"
[ "$(./get-config.sh core-sw-01 --history | wc -l)" = 2 ] || fail "two versions in the history"
ok "two versions in the history"
lacks "$(./get-config.sh core-sw-01 "$first")" 'dist-01' "the old version can be read back by time"
has "$(./get-config.sh core-sw-01 "$(date -u +%F)")" 'dist-01' "a date means the end of that day"
[ "$(code ./get-config.sh core-sw-01 2001-01-01)" = 1 ] || fail "a date before the first backup is an error"
ok "a date before the first backup is an error"

# A backup that is too old
has "$(./check-backups.sh 0 || true)" 'core-sw-01: last backup was' "check-backups.sh reports an old backup"

# A secret the filters miss
sed -i 's/^end$/crypto thing password CANARYmissed\nend/' test-data/running-config
./backup-now.sh core-sw-01 >/dev/null
[ "$(code ./check-secrets.sh)" = 1 ] || fail "check-secrets.sh catches a missed secret"
ok "check-secrets.sh catches a missed secret"
report=$(./check-secrets.sh || true)
has "$report" 'core-sw-01:' "the report names the device"
lacks "$report" CANARY "the report never prints the secret"

[ "$(code ./backup-now.sh not-a-device)" = 2 ] || fail "backup-now.sh refuses an unknown device"
ok "backup-now.sh refuses an unknown device"

# A device that stops answering
docker compose exec -T -u oxidized oxidized bash -c 'echo "dead-sw-02;172.31.250.99;ios" >> ~/.config/oxidized/router.db'
docker compose restart oxidized >/dev/null 2>&1
wait_for "a failed backup sends an alert" 'grep "/hook.*Config backup failed: dead-sw-02" test-data/alerts.log'
wait_for "the alert is emailed too" 'grep -A8 "^noc@example.com" test-data/mail.log | grep "Config backup failed: dead-sw-02"'
report=$(./check-backups.sh || true)
has "$report" 'dead-sw-02: last attempt ended in no_connection' "check-backups.sh names the dead device"
lacks "$report" 'core-sw-01' "the good device is still backed up"
[ "$(code ./check-backups.sh)" = 1 ] || fail "check-backups.sh fails for a dead device"
ok "check-backups.sh fails for a dead device"
[ "$(code ./backup-now.sh dead-sw-02)" = 1 ] || fail "backup-now.sh fails for a dead device"
ok "backup-now.sh fails for a dead device"

# Oxidized itself down
docker compose stop oxidized >/dev/null 2>&1
[ "$(code ./check-backups.sh)" = 2 ] || fail "check-backups.sh fails when Oxidized is down"
ok "check-backups.sh fails when Oxidized is down"
grep -q '/hook.*Oxidized is not answering' test-data/alerts.log || fail "an alert is sent when Oxidized is down"
ok "an alert is sent when Oxidized is down"
lacks "$(cat test-data/alerts.log)" CANARY "no alert holds a secret"

echo "All $passed checks passed."
