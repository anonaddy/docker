#!/bin/sh
set -eu

# Run in a disposable container. Leave the first mode unset to test the default.
export REDIS_HOST=127.0.0.1
# An empty state volume may start out owned by root.
chown root:root /var/lib/rspamd
unset RSPAMD_MODE RSPAMD_LOG_LEVEL RSPAMD_HISTORY_ROWS
for mode in default tag observe enforce; do
  if [ "$mode" != default ]; then
    export RSPAMD_MODE="$mode"
    export RSPAMD_LOG_LEVEL=notice
    export RSPAMD_HISTORY_ROWS=1000
  fi
  /etc/s6-overlay/scripts/config-rspamd
  rspamadm configtest
  rspamadm configdump -j >/tmp/rspamd.json
  php -d zend.assertions=1 -d assert.exception=1 -r '
    $config = json_decode(file_get_contents("/tmp/rspamd.json"), true, 512, JSON_THROW_ON_ERROR);
    $headers = $config["milter_headers"];
    $actions = $config["actions"];
    $dmarc = $config["dmarc"]["actions"];
    $enforce = in_array($argv[1], ["default", "enforce"]);
    assert($config["logging"]["level"] === ($argv[1] === "default" ? "error" : "notice"));
    assert($config["history_redis"]["nrows"] === ($argv[1] === "default" ? 200 : 1000));
    assert($config["history_redis"]["subject_privacy"] === true);
    assert(in_array("add_dmarc_allow_header", $headers["use"]));
    assert(in_array("add_should_quarantine_header", $headers["use"]) === $enforce);
    assert(in_array("spam-header", $headers["use"]) === ($argv[1] !== "observe"));
    assert(($config["greylist"]["enabled"] ?? true) === $enforce);
    if ($enforce) {
        assert($dmarc["reject"] === "reject" && $dmarc["quarantine"] === "add_header");
        assert($actions["reject"] == 500);
    } else {
        assert(!$dmarc);
        foreach (["reject", "greylist", "rewrite_subject"] as $action) {
            assert(array_key_exists($action, $actions) && $actions[$action] === null);
        }
        assert(array_key_exists("add_header", $actions));
        assert($argv[1] === "tag" ? $actions["add_header"] == 6 : $actions["add_header"] === null);
    }
  ' "$mode"
done

if RSPAMD_MODE=invalid /etc/s6-overlay/scripts/config-rspamd; then
  echo "Invalid Rspamd mode was accepted" >&2
  exit 1
fi

if RSPAMD_LOG_LEVEL=invalid /etc/s6-overlay/scripts/config-rspamd; then
  echo "Invalid Rspamd log level was accepted" >&2
  exit 1
fi

for rows in 0 -1 1.5 1000000000 '1; subject_privacy = false'; do
  if RSPAMD_HISTORY_ROWS="$rows" /etc/s6-overlay/scripts/config-rspamd; then
    echo "Invalid Rspamd history limit was accepted: $rows" >&2
    exit 1
  fi
done
RSPAMD_ENABLE=false RSPAMD_MODE=invalid RSPAMD_LOG_LEVEL=invalid RSPAMD_HISTORY_ROWS=0 \
  /etc/s6-overlay/scripts/config-rspamd

check_controller() {
  /etc/s6-overlay/scripts/config-rspamd
  /etc/s6-overlay/scripts/init-rspamd
  rspamadm configtest
  test "$(stat -c '%a:%U' /etc/rspamd/local.d/worker-controller.inc)" = 600:rspamd
  rspamadm configdump -j | php -d zend.assertions=1 -d assert.exception=1 -r '
    $config = json_decode(stream_get_contents(STDIN), true, 512, JSON_THROW_ON_ERROR);
    [$controller] = array_column($config["worker"], "controller");
    assert($controller["allow_file_and_shm_inputs"] === false);
    assert($controller["bind_socket"] === $argv[1]);
    if ($argv[1] === "*:11334") {
        assert($controller["password"] === getenv("test_password"));
        assert($controller["enable_password"] === getenv("test_password"));
    } else {
        assert(($controller["password"] ?? null) !== getenv("test_password"));
        assert(!isset($controller["enable_password"]));
    }
  ' "$1"
}

unset RSPAMD_WEB_PASSWORD RSPAMD_WEB_PASSWORD_FILE
# Reconfiguring must restore the submission rule even if the file exists.
: >/etc/rspamd/local.d/settings.conf
export test_password='test "$CONFDIR" \ pass'
check_controller '127.0.0.1:11334'
RSPAMD_WEB_PASSWORD="$test_password" check_controller '*:11334'
printf '%s\n' "$test_password" >/tmp/controller-password
RSPAMD_WEB_PASSWORD_FILE=/tmp/controller-password check_controller '*:11334'
# Reconfiguring the same container must clear the old remote credentials.
RSPAMD_WEB_PASSWORD=null check_controller '127.0.0.1:11334'

# Exercise both listeners from the same IP, with a forged MTA-Name in the mail.
mkdir -p /data/postfix/queue
/etc/s6-overlay/scripts/config-postfix >/dev/null
postconf -e "virtual_mailbox_domains=$ANONADDY_DOMAIN" "defer_transports=anonaddy"

# No Redis or DNS server is available in this isolated container.
: >/etc/rspamd/local.d/redis.conf
echo 'dns { nameserver = ["127.0.0.1"]; timeout = 0.1; retransmits = 1; }' >/etc/rspamd/local.d/options.inc
echo 'sign_local = true;' >>/etc/rspamd/local.d/arc.conf
cat >/etc/rspamd/lua.local.d/test.lua <<'EOF'
rspamd_config:register_symbol({
  name = 'TEST_SPAM',
  score = 30,
  callback = function() return true end,
})
EOF
rspamd -f -u rspamd -g rspamd &
pid=$!
trap 'postfix stop; kill "$pid"' EXIT
curl -fs --retry 4 --retry-connrefused http://127.0.0.1:11334/ping
postfix start
for port in 25 10025; do
  curl -fsS --crlf --url "smtp://127.0.0.1:$port" --mail-from "sender@$ANONADDY_DOMAIN" \
    --mail-rcpt "test@$ANONADDY_DOMAIN" --upload-file - <<EOF
From: sender@$ANONADDY_DOMAIN
To: test@$ANONADDY_DOMAIN
Subject: test $port
MTA-Name: anonaddy-submission
X-AnonAddy-Spam: Yes

Synthetic test
EOF
done

for id in $(postqueue -j | php -r 'while ($line = fgets(STDIN)) echo json_decode($line)->queue_id, PHP_EOL;'); do
  postcat -hq "$id" >/tmp/headers
  if grep -q '^Subject: test 25$' /tmp/headers; then
    grep -q '^X-AnonAddy-Should-Quarantine: Yes' /tmp/headers
    inbound=ok
  elif grep -q '^Subject: test 10025$' /tmp/headers; then
    grep -q '^DKIM-Signature:' /tmp/headers
    grep -q '^ARC-Seal:' /tmp/headers
    grep -q 'anonaddy-submission;' /tmp/headers
    grep -q '^X-AnonAddy-Spam: Yes' /tmp/headers
    ! grep -q '^X-AnonAddy-Should-Quarantine:' /tmp/headers || exit 1
    outbound=ok
  fi
done
test "${inbound:-}" = ok
test "${outbound:-}" = ok
curl -fsS http://127.0.0.1:11334/stat | php -d zend.assertions=1 -d assert.exception=1 -r '
  $stats = json_decode(stream_get_contents(STDIN), true, 512, JSON_THROW_ON_ERROR);
  assert($stats["actions"]["add header"] === 1);
  assert($stats["actions"]["no action"] === 1);
'
