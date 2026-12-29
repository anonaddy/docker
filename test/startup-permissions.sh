#!/bin/sh
set -eu

scripts=/etc/s6-overlay/scripts
# Simulate an existing volume from before the ownership change.
key="/data/dkim/$ANONADDY_DOMAIN.private"
custom=/data/dkim/custom/signing.pem
mkdir -p /data/dkim/custom
touch "$key" "$custom"
chmod 0600 "$custom"
chmod 0755 "$key"
chown -R anonaddy:anonaddy /data/dkim
chown anonaddy:anonaddy /data
chmod 0700 /data
touch /data/.env /data/postfix-main.alt.cf
PUID=1422 PGID=1422 "$scripts/fix-uidgid"
"$scripts/fix-perms"

for path in /data /data/dkim /data/dkim/custom "$key" "$custom" /data/postfix /data/.env /data/postfix-main.alt.cf \
  /tpls /tpls/etc/php84/conf.d/override.ini /var/www/anonaddy/config; do
  test "$(stat -c %u "$path")" = 0
  gosu anonaddy test ! -w "$path"
done
gosu rspamd test ! -r /data/.env
for dir in /data/dkim /data/dkim/custom; do
  test "$(stat -c %a "$dir")" = 750
done
for file in "$key" "$custom"; do
  test "$(stat -c %a "$file")" = 640
  gosu anonaddy test -r "$file"
done
for path in /data/config /data/storage /data/.gnupg /var/www/anonaddy/bootstrap/cache; do
  gosu anonaddy test -w "$path"
done

# Cache evaluation must run with application privileges. Only the service
# selection that follows needs permission to write the bundle directory.
gosu anonaddy tee /var/www/anonaddy/bootstrap/cache/config.php >/dev/null <<'PHP'
<?php
if (is_writable('/data') || !is_writable('/data/storage')) {
    exit(1);
}
return ['queue' => ['default' => 'redis']];
PHP
"$scripts/runtime-bundles"
test ! -d /etc/s6-overlay/s6-rc.d/user
test -f /etc/s6-overlay/user-bundles.d/user/contents.d/queue

expect_rejection() {
  if "$scripts/fix-perms"; then
    echo >&2 "Accepted $1"
    exit 1
  fi
}

chown anonaddy /data/postfix-main.alt.cf
expect_rejection "an application-owned Postfix override"
chown root /data/postfix-main.alt.cf
chmod 0664 /data/.env
expect_rejection "a group-writable override"
chmod 0600 /data/.env
ln -s /data/storage/mail.log /data/postfix/mail.log
expect_rejection "a symlinked mail log"
