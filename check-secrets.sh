#!/bin/bash
# Looks through the latest backups for passwords and keys that were saved in readable form.
# Prints the device, line number and setting, never the secret. It knows the common patterns, not all of them.
# Exit codes: 0 nothing found, 1 something to look at, 2 no backups to check.
set -uo pipefail
cd "$(dirname "$0")" || exit 2

git_box=(docker compose exec -T -u oxidized oxidized git --git-dir=/home/oxidized/.config/oxidized/configs.git)
"${git_box[@]}" rev-parse -q --verify HEAD >/dev/null 2>&1 || { echo "No backups yet." >&2; exit 2; }

pattern='(password|passwd|passphrase|secret|community|psk|pre-shared-key|key-string|shared-key|private-key|phash|md5-key|auth-key|priv-key|server-key)'
# Lines where Oxidized already took the value out, and lines that only mention a password.
hidden='<[^>]*(hidden|removed|redacted)[^>]*>'
harmless='(service password-encryption|password-policy|password-encryption|no .*password|key generate|BEGIN CERTIFICATE)'

found=$("${git_box[@]}" grep -n -i -E "${pattern}[\"']?[ =:>]+[^ ]" HEAD -- . |
  sed 's/^HEAD://' |
  grep -v -i -E "$hidden" |
  grep -v -i -E "$harmless" |
  sed -E "s/^([^:]+:[0-9]+:).*$pattern.*/\1 \2/I")

if [ -n "$found" ]; then
  echo "Check these lines (device:line: setting):"
  echo "$found"
  exit 1
fi
echo "No readable secrets found in the latest backups."
