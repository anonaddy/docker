#!/bin/sh
set -eu

# Run in a disposable container. Leave the first mode unset to test the default.
export REDIS_HOST=127.0.0.1
unset RSPAMD_MODE
for mode in default tag observe enforce; do
  if [ "$mode" != default ]; then
    export RSPAMD_MODE="$mode"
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
RSPAMD_ENABLE=false RSPAMD_MODE=invalid /etc/s6-overlay/scripts/config-rspamd
