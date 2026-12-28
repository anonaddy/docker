#!/bin/sh
set -eu

active=$(s6-rc -a list)
expected="nginx php-fpm postfix postfix-logs cron"
absent=""

if [ "${1:-sync}" = redis ]; then
  expected="$expected queue"
else
  absent="$absent queue"
fi
if [ "${2:-true}" = true ]; then
  expected="$expected rspamd"
else
  absent="$absent rspamd"
fi

for service in $expected; do
  printf '%s\n' "$active" | grep -qx "$service"
  test "$(s6-svstat -o up,wantedup "/run/service/$service")" = "true true"
done

for service in $absent; do
  if printf '%s\n' "$active" | grep -qx "$service"; then
    echo "Unexpected active service: $service" >&2
    exit 1
  fi
done

curl -fsS -o /dev/null http://127.0.0.1:8000/login
postfix status
# The setgid Postfix helpers still need to traverse the queue path.
s6-setuidgid "${PUID}:${PGID}" postqueue -p >/dev/null

for file in /var/www/anonaddy/.env /var/www/anonaddy/bootstrap/cache/config.php; do
  test "$(stat -c %a "$file")" = 600
  gosu anonaddy test -r "$file"
  gosu postfix test ! -r "$file"
  gosu rspamd test ! -r "$file"
done

# The scheduler needs read access both at startup and after log rotation.
gosu anonaddy test -r "$(postconf -h maillog_file)"
test "$(postconf -h maillog_file_permissions)" = 0640
test -g /data/postfix
test "$(stat -c %G /data/postfix)" = anonaddy
