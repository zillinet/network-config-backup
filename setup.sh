#!/bin/bash
# Makes your live settings files from the examples. Never overwrites a file that exists.
set -euo pipefail
cd "$(dirname "$0")"

umask 077
copy() {
  if [ -e "$2" ]; then
    echo "kept     $2"
  else
    cp "$1" "$2"
    echo "created  $2"
  fi
}
copy .env.example .env
for name in config router.db alerts.env msmtprc; do
  copy "oxidized/$name.example" "oxidized/$name"
done

cat <<'EOF'

Next:
  1. oxidized/config      the login for your devices
  2. oxidized/router.db   your devices
  3. oxidized/alerts.env  where alerts go
  4. docker compose up -d
EOF
