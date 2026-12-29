#!/bin/sh
set -eu

# Run in an isolated container. Keep both messages queued for inspection.
mkdir -p /data/postfix/queue
if [ "$RSPAMD_ENABLE" = true ]; then
  # Configure the milter but leave it offline to exercise fail-open delivery.
  mkdir -p /data/dkim
  touch "/data/dkim/$ANONADDY_DOMAIN.private"
fi
/etc/s6-overlay/scripts/config-anonaddy
/etc/s6-overlay/scripts/config-postfix >/dev/null
helo="permit_mynetworks, permit_sasl_authenticated, reject_invalid_helo_hostname, reject_non_fqdn_helo_hostname"
if [ "${POSTFIX_REJECT_UNKNOWN_HELO_HOSTNAME:-true}" = true ]; then
  helo="$helo, reject_unknown_helo_hostname"
fi
test "$(postconf -h smtpd_helo_restrictions)" = "$helo"

listeners=$(postconf -M | awk '$2 == "inet" && $1 ~ /(^|:)10025$/ { print $1 }')
if [ "$listeners" != "127.0.0.1:10025" ]; then
  echo "Expected only 127.0.0.1:10025 for app submission, found: ${listeners:-none}" >&2
  exit 1
fi
postconf -e "virtual_mailbox_domains=$ANONADDY_DOMAIN" "defer_transports=anonaddy"
postfix start
trap 'cat /data/postfix/mail.log; postfix stop' EXIT

submit() {
  curl -fsS --crlf --url "smtp://127.0.0.1:$1" --mail-from sender@example.org \
    --mail-rcpt "test@$ANONADDY_DOMAIN" --upload-file - <<EOF
From: sender@example.org
Sender: sender@example.org
Subject: $2
X-AnonAddy-Dmarc-Allow: test
x-anonaddy-dmarc-allow: test
X-AnonAddy-Authentication-Results: test
X-AnonAddy-Spam: test
X-AnonAddy-Should-Quarantine: test
X-AnonAddy-Quarantine-Reason: test
X-AnonAddy-Original-Sender: sender@example.org
Content-Type: message/rfc822

From: attached@example.org
X-AnonAddy-Spam: attached

Attached message
EOF
}

submit 25 inbound
port=$(sed -n 's/^MAIL_PORT="\([0-9]*\)"$/\1/p' /var/www/anonaddy/.env)
submit "$port" forwarded

for id in $(postqueue -j | php -r 'while ($line = fgets(STDIN)) echo json_decode($line)->queue_id, PHP_EOL;'); do
  postcat -hq "$id" >/tmp/headers
  grep -q '^X-AnonAddy-Original-Sender: sender@example.org' /tmp/headers
  postcat -bq "$id" | grep -q '^X-AnonAddy-Spam: attached'
  if [ "$POSTFIX_STRIP_SENDER_HEADER" = true ]; then
    ! grep -q '^Sender:' /tmp/headers || exit 1
  else
    grep -q '^Sender:' /tmp/headers
  fi
  if grep -q '^Subject: inbound' /tmp/headers; then
    ! grep -i '^X-AnonAddy-.*: test' /tmp/headers || exit 1
    inbound=ok
  elif grep -q '^Subject: forwarded' /tmp/headers; then
    test "$(grep -ic '^X-AnonAddy-.*: test' /tmp/headers)" = 6
    forwarded=ok
  fi
done
test "${inbound:-}" = ok
test "${forwarded:-}" = ok
