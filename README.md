<p align="center"><a href="https://github.com/anonaddy/docker" target="_blank"><img height="128" src="https://raw.githubusercontent.com/anonaddy/docker/master/.github/docker-anonaddy.jpg"></a></p>

<p align="center">
  <a href="https://hub.docker.com/r/anonaddy/anonaddy/tags?page=1&ordering=last_updated"><img src="https://img.shields.io/github/v/tag/anonaddy/docker?label=version&style=flat-square" alt="Latest Version"></a>
  <a href="https://github.com/anonaddy/docker/actions?workflow=build"><img src="https://img.shields.io/github/actions/workflow/status/anonaddy/docker/build.yml?branch=master&label=build&logo=github&style=flat-square" alt="Build Status"></a>
  <a href="https://hub.docker.com/r/anonaddy/anonaddy/"><img src="https://img.shields.io/docker/stars/anonaddy/anonaddy.svg?style=flat-square&logo=docker" alt="Docker Stars"></a>
  <a href="https://hub.docker.com/r/anonaddy/anonaddy/"><img src="https://img.shields.io/docker/pulls/anonaddy/anonaddy.svg?style=flat-square&logo=docker" alt="Docker Pulls"></a>
  <br /><a href="https://github.com/sponsors/crazy-max"><img src="https://img.shields.io/badge/sponsor-crazy--max-181717.svg?logo=github&style=flat-square" alt="Become a sponsor"></a>
  <a href="https://www.paypal.me/crazyws"><img src="https://img.shields.io/badge/donate-paypal-00457c.svg?logo=paypal&style=flat-square" alt="Donate Paypal"></a>
</p>

## About

Docker image for [addy.io](https://addy.io/), an anonymous email forwarding service. 

> [!TIP]
> Want to be notified of new releases? Check out 🔔 [Diun (Docker Image Update Notifier)](https://github.com/crazy-max/diun)
> project!

___

* [Features](#features)
* [Build locally](#build-locally)
* [Image](#Image)
* [Environment variables](#environment-variables)
  * [General](#general)
  * [App](#app)
  * [Database](#database)
  * [Redis](#redis)
  * [Mail](#mail)
  * [Postfix](#postfix)
  * [RSPAMD](#rspamd)
* [Volumes](#volumes)
* [Ports](#ports)
* [Usage](#usage)
  * [Docker Compose](#docker-compose)
* [Upgrade](#upgrade)
* [Notes](#notes)
  * [`anonaddy` command](#anonaddy-command)
  * [Create user](#create-user)
  * [Generate DKIM private/public keypair](#generate-dkim-privatepublic-keypair)
  * [Generate GPG key](#generate-gpg-key)
  * [Define additional env vars](#define-additional-env-vars)
  * [Background jobs](#background-jobs)
  * [Override Postfix main configuration](#override-postfix-main-configuration)
  * [Spamhaus DQS configuration](#spamhaus-dqs-configuration)
  * [Rspamd filtering modes](#rspamd-filtering-modes)
* [Contributing](#contributing)
* [License](#license)

## Features

* Run as non-root user
* Multi-platform image
* [s6-overlay](https://github.com/just-containers/s6-overlay/) as process supervisor
* [Traefik](https://github.com/containous/traefik-library-image) as reverse proxy and creation/renewal of Let's Encrypt certificates (see [this template](examples/traefik))

## Build locally

```console
git clone https://github.com/anonaddy/docker.git docker-addy
cd docker-addy

# Build image and output to docker (default)
docker buildx bake

# Build multi-platform image
docker buildx bake image-all
```

## Image

Following platforms for this image are available:

```
$ docker buildx imagetools inspect anonaddy/anonaddy --format "{{json .Manifest}}" | \
  jq -r '.manifests[] | select(.platform.os != null and .platform.os != "unknown") | .platform | "\(.os)/\(.architecture)\(if .variant then "/" + .variant else "" end)"'

linux/amd64
linux/arm64
```

## Environment variables

### General

* `TZ`: The timezone assigned to the container (default `UTC`)
* `PUID`: user id (default `1000`)
* `PGID`: group id (default `1000`)
* `MEMORY_LIMIT`: PHP memory limit (default `256M`)
* `UPLOAD_MAX_SIZE`: Upload max size (default `16M`)
* `NGINX_WORKER_PROCESSES`: Number of Nginx worker processes (default `auto`)
* `CLEAR_ENV`: Clear environment in FPM workers (default `yes`)
* `OPCACHE_MEM_SIZE`: PHP OpCache memory consumption (default `128`)
* `LISTEN_IPV6`: Enable IPv6 for Nginx and Postfix (default `true`)
* `REAL_IP_FROM`: Trusted addresses that are known to send correct replacement addresses (default `0.0.0.0/32`)
* `REAL_IP_HEADER`: Request header field whose value will be used to replace the client address (default `X-Forwarded-For`)
* `LOG_IP_VAR`: Use another variable to retrieve the remote IP address for access [log_format](http://nginx.org/en/docs/http/ngx_http_log_module.html#log_format) on Nginx. (default `remote_addr`)
* `LOG_CROND`: Enable crond logging. (default `true`)

### App

* `APP_NAME`: Name of the application (default `addy.io`)
* `APP_KEY`: Application key for encrypter service. You can generate one through `anonaddy key:generate --show` or `echo "base64:$(openssl rand -base64 32)"`. **required**
* `APP_DEBUG`: Enables or disables debug mode, used to troubleshoot issues (default `false`)
* `APP_URL`: The URL of your installation
* `QUEUE_CONNECTION`: Job execution mode, `sync` or `redis` (default `sync`). See [Background jobs](#background-jobs) for Redis queue setup.
* `ANONADDY_RETURN_PATH`: Return-path header for outbound emails
* `ANONADDY_ADMIN_USERNAME`: If set this value will be used and allow you to receive forwarded emails at the root domain
* `ANONADDY_ENABLE_REGISTRATION`: If set to false this will prevent new users from registering on the site (default `true`)
* `ANONADDY_DOMAIN`: Root domain to receive email from **required**
* `ANONADDY_HOSTNAME`: FQDN hostname for your server used to validate records on custom domains that are added by users
* `ANONADDY_DNS_RESOLVER`: Custom domains that are added by users to validate records (default `127.0.0.1`)
* `ANONADDY_ALL_DOMAINS`: If you would like to have other domains to use (e.g. `@username.example2.com`), set a comma separated list like so, `example.com,example2.com` (default `$ANONADDY_DOMAIN`)
* `ANONADDY_NON_ADMIN_SHARED_DOMAINS`: If set to false this will prevent any non-admin users from being able to create shared domain aliases at any domains that have been set for `$ANONADDY_ALL_DOMAINS` (default `true`)
* `ANONADDY_SECRET`: Long random string used when hashing data for the anonymous replies **required**
* `ANONADDY_LIMIT`: Number of emails a user can forward and reply per hour (default `200`)
* `ANONADDY_BANDWIDTH_LIMIT`: Monthly bandwidth limit for users in bytes domains to use (default `104857600`)
* `ANONADDY_BANDWIDTH_LIMIT_ENABLED`: If set to false this will disable the monthly bandwidth enforcement (default `true`)
* `ANONADDY_NEW_ALIAS_LIMIT`: Number of new aliases a user can create each hour (default `10`)
* `ANONADDY_ADDITIONAL_USERNAME_LIMIT`: Number of additional usernames a user can add to their account (default `10`)
* `ANONADDY_SIGNING_KEY_FINGERPRINT`: Fingerprint of the [GPG key](#generate-gpg-key) used to sign forwarded emails.
* `ANONADDY_DKIM_SIGNING_KEY`: Path to the private DKIM signing key to be used to sign emails for custom domains.
* `ANONADDY_DKIM_SELECTOR`: Selector for the current DKIM signing key (default `default`)

> [!NOTE]
> `APP_KEY_FILE`, `ANONADDY_SECRET_FILE` and `ANONADDY_SIGNING_KEY_FINGERPRINT_FILE`
> can be used to fill in the value from a file, especially for Docker's secrets
> feature.

### Database

* `DB_HOST`: MySQL database hostname / IP address **required**
* `DB_PORT`: MySQL database port (default `3306`)
* `DB_DATABASE`: MySQL database name (default `anonaddy`)
* `DB_USERNAME`: MySQL user (default `anonaddy`)
* `DB_PASSWORD`: MySQL password
* `DB_TIMEOUT`: Time in seconds after which we stop trying to reach the MySQL server (useful for clusters, default `60`)

> [!NOTE]
> `DB_USERNAME_FILE` and `DB_PASSWORD_FILE` can be used to fill in the value
> from a file, especially for Docker's secrets feature.

### Redis

* `REDIS_HOST`: Redis hostname / IP address
* `REDIS_PORT`: Redis port (default `6379`)
* `REDIS_PASSWORD`: Redis password

> [!NOTE]
> `REDIS_PASSWORD_FILE` can be used to fill in the value from a file, especially
> for Docker's secrets feature.

### Mail

* `MAIL_FROM_NAME`: From name (default `addy.io`)
* `MAIL_FROM_ADDRESS`: From email address (default `addy@${ANONADDY_DOMAIN}`)
* `MAIL_ENCRYPTION`: Encryption protocol to send e-mail messages (default `null`)

### Postfix

* `POSTFIX_DEBUG`: Enable debug (default `false`)
* `POSTFIX_MYNETWORKS`: Trusted SMTP clients that may relay outbound mail through Postfix (default `127.0.0.0/8 [::ffff:127.0.0.0]/104 [::1]/128`)
* `POSTFIX_MESSAGE_SIZE_LIMIT`: The maximal size in bytes of a message, including envelope information (default `26214400`)
* `POSTFIX_REJECT_UNKNOWN_HELO_HOSTNAME`: Reject clients whose HELO or EHLO hostname cannot be resolved in DNS (default `true`). Set to `false` to skip this lookup while still requiring a valid, fully qualified hostname.
* `POSTFIX_REJECT_UNKNOWN_REVERSE_CLIENT_HOSTNAME`: Reject clients when their IP address has no reverse DNS entry (default `true`)
* `POSTFIX_STRIP_SENDER_HEADER`: Strip the Sender header from incoming emails to prevent SES rejection issues (default `false`)
* `POSTFIX_SMTPD_TLS`: Enabling TLS in the Postfix SMTP server (default `false`, possible values: `true`|`may`|`encrypt`|`ask`|`require`, see [Postfix TLS README](https://www.postfix.org/TLS_README.html#client_tls_levels))
* `POSTFIX_SMTPD_TLS_CERT_FILE`: File with the Postfix SMTP server RSA certificate in PEM format
* `POSTFIX_SMTPD_TLS_ECCERT_FILE`: File with the Postfix SMTP server RSA private key in PEM format
* `POSTFIX_SMTPD_TLS_ECKEY_FILE`: File with the Postfix SMTP server ECC certificate in PEM format
* `POSTFIX_SMTPD_TLS_KEY_FILE`: File with the Postfix SMTP server ECC private key in PEM format
* `POSTFIX_SMTP_TLS`: Enabling TLS in the Postfix SMTP client (default `false`, possible values: `true`|`may`|`encrypt`|`dane`|`dane-only`|`verify`|`secure`, see [Postfix TLS README](https://www.postfix.org/TLS_README.html#server_vrfy_client))
* `POSTFIX_RELAYHOST`: Default host to send mail to
* `POSTFIX_RELAYHOST_AUTH_ENABLE`: Enable client-side authentication for relayhost (default `false`)
* `POSTFIX_RELAYHOST_USERNAME`: Postfix SMTP Client username for relayhost authentication
* `POSTFIX_RELAYHOST_PASSWORD`: Postfix SMTP Client password for relayhost authentication
* `POSTFIX_RELAYHOST_SSL_ENCRYPTION`: enable SSL encrpytion over SMTP where TLS is not available. (default `false`, possible values: `true`|`tls_policy`, `tls_policy` uses the policy defined by `POSTFIX_SMTP_TLS`)
* `POSTFIX_SMTP_TLS_DOMAINS_EXCEPTIONS`: Comma-separated list of domains with TLS exceptions (`TLS policy`: `may`)
* `POSTFIX_SPAMHAUS_DQS_KEY`: Personal key for [Spamhaus DQS](#spamhaus-dqs-configuration)

> [!NOTE]
> `POSTFIX_RELAYHOST_USERNAME_FILE` and `POSTFIX_RELAYHOST_PASSWORD_FILE` can be
> used to fill in the value from a file, especially for Docker's secrets feature.

> [!WARNING]
> Do not add Docker bridge, proxy, VPN, or private LAN ranges to `POSTFIX_MYNETWORKS`
> unless every client in those ranges is trusted to relay mail. Docker port
> publishing and proxies can make external SMTP clients appear as private bridge
> addresses.
> If Docker or a proxy makes public SMTP clients appear as a local bridge address
> without reverse DNS, set `POSTFIX_REJECT_UNKNOWN_REVERSE_CLIENT_HOSTNAME=false`
> instead of trusting that bridge range.

### RSPAMD

* `RSPAMD_ENABLE`: Enable Rspamd service. (default `false`)
* `RSPAMD_MODE`: [Spam filtering policy](#rspamd-filtering-modes) (default `enforce`)
* `RSPAMD_LOG_LEVEL`: Set the log level to `error` (default), `warning`, `notice`, `info`, `silent` or `debug`.
* `RSPAMD_HISTORY_ROWS`: Scans kept in Redis, 1 to 999999999 (default `200`).
* `RSPAMD_WEB_PASSWORD`: Controller password. Setting it makes the controller listen on all container interfaces. An empty value or the legacy value `null` keeps it on container loopback (default).
* `RSPAMD_SECURE_IP`: When a controller password is configured, allow passwordless access from this trusted CIDR (default `127.0.0.1/32`).
* `RSPAMD_NO_LOCAL_ADDRS`: Disable Rspamd local networks (default `false`)
* `RSPAMD_SMTPD_MILTERS`: A list of Milter (space or comma as separated) applications for new mail that arrives (default `inet:127.0.0.1:11332`)
* `RSPAMD_GREYLIST_ENABLE`: Whether to enable greylisting in rspamd (default `true`)
* `BLOCKLIST_API_ALLOWED_IPS`: Comma-separated list of allowed IPs for blocklist API (default `127.0.0.1`)
* `BLOCKLIST_API_SECRET`: Secret key for blocklist API

> [!NOTE]
> `RSPAMD_WEB_PASSWORD_FILE` can be used to fill in the value from a file,
> especially for Docker's secrets feature.

Rspamd uses the container hostname in its Redis history key. Set a stable
`hostname` as in the [Rspamd example](examples/rspamd/compose.yml) to keep
history visible across container recreations.

> [!WARNING]
> DKIM private key must be located in `/data/dkim/${ANONADDY_DOMAIN}.private`.
> You can generate a DKIM private/public keypair by following [this note](#generate-dkim-privatepublic-keypair).

> [!WARNING]
> Rspamd service is disabled if DKIM private key is not found

> [!WARNING]
> Rspamd service needs to be enabled for the reply anonymously feature to work.  
> See [#169](https://github.com/anonaddy/docker/issues/169#issuecomment-1232577449) for more details.


## Volumes

* `/data`: Contains storage
* `/var/lib/rspamd`: Optional storage for Rspamd statistics, throughput graphs and caches. Keep this directory private as it also contains DKIM key copies.

> [!WARNING]
> Startup takes root ownership of `/data`, `/data/dkim` and `/data/postfix`,
> including on bind mounts. Use a dedicated volume. The application owns
> `/data/storage`, `/data/config` and `/data/.gnupg` using `PUID` and `PGID`.
>
> Overrides at `/data/.env` and `/data/postfix-main.alt.cf` must be root-owned
> regular files without group or other write access. Symlinks are rejected.

## Ports

* `8000`: HTTP port (addy.io)
* `11334`: HTTP port (rspamd web dashboard)
* `25`: SMTP port (postfix)

> [!IMPORTANT]
> On port 25, Postfix strips incoming addy.io DMARC, authentication results,
> spam and quarantine headers before passing mail to the configured milter.
> This also applies to headers supplied by an upstream relay. The application
> submits forwarded mail on `127.0.0.1:10025` to preserve its own headers.
>
> If you set `MAIL_PORT` in `/data/.env` for local submission, use `10025`.
> If you override `MAIL_HOST` for an external relay, set `MAIL_PORT` to that
> relay's port. Reserve loopback port 10025 if you use host networking.

## Usage

### Docker Compose

Docker compose is the recommended way to run this image. You can use the following
[docker compose template](examples/compose/compose.yml), then run the container:

```console
docker compose up -d
docker compose logs -f
```

## Upgrade

```console
docker compose pull
docker compose up -d
```

## Notes

### `anonaddy` command

If you want to use the artisan command to perform common server operations like
manage users, passwords and more, type:

```console
docker compose exec addy anonaddy <command>
```

For example to list all available commands:

```console
docker compose exec addy anonaddy list
```

### Create user

```console
docker compose exec addy anonaddy anonaddy:create-user "username" "webmaster@example.com"
```

### Generate DKIM private/public keypair

```console
docker compose run --entrypoint '' addy gen-dkim
```

```text
generating private and storing in data/dkim/example.com.private
generating DNS TXT record with public key and storing it in data/dkim/example.com.txt

default._domainkey IN TXT ( "v=DKIM1; k=rsa; "
        "p=***"
        "***"
) ;
```

The keypair will be available in `/data/dkim`.

### Generate GPG key

To sign forwarded emails without a passphrase prompt, generate a dedicated
signing key in the running container. Replace `addy@example.com` in both
commands with your `MAIL_FROM_ADDRESS`.

> [!WARNING]
> The private key is stored without a passphrase in `/data/.gnupg`. Anyone
> who can read it can sign messages as you. Restrict access to the data
> volume and its backups.

```console
docker compose exec -T --user anonaddy addy gpg --batch --pinentry-mode loopback --passphrase '' --quick-generate-key 'addy.io <addy@example.com>' default sign
docker compose exec -T --user anonaddy addy gpg --list-secret-keys addy@example.com
```

Copy the full fingerprint shown below the `sec` line into
`ANONADDY_SIGNING_KEY_FINGERPRINT` in `addy.env`, then run
`docker compose up -d addy` to apply the change. Renew or replace the key
before the expiration date shown on the `sec` line.

### Define additional env vars

You can define additional environment variables that will be used by the app
by creating a root-owned file named `.env` in `/data`. See the
[volume permissions](#volumes).

### Background jobs

With `QUEUE_CONNECTION=redis`, all queued application jobs, including email
delivery and notifications, run in the background. The worker uses the configured
Redis server and queue. Other queue connections require an externally managed
worker.

The worker allows three attempts with a five-second retry delay and a 60-second
timeout. Job-specific retry and timeout settings take precedence. The timeout is
shorter than the application's 90-second Redis retry interval.

The Compose examples enable Redis append-only persistence in `./redis`. When
enabling queues, set `stop_grace_period: 90s` on the `addy` service so the worker
can finish its current job during shutdown. The native s6-overlay v3 queue
service allows 65 seconds for the worker to stop.

Drain pending jobs before switching back to `sync`, since that mode does
not start a worker. Failed jobs can be inspected with `anonaddy queue:failed` and
retried with `anonaddy queue:retry <id>`.

### Override Postfix main configuration

In some cases you may want to override the default Postfix main configuration
to fit your infrastructure. To do so, you can create a file named
`postfix-main.alt.cf` in `/data` with the [volume permissions](#volumes) above.
This replaces the generated configuration. **Use at your own risk**.

> [!WARNING]
> Container has to be restarted to propagate changes

### Spamhaus DQS configuration

If a public DNS resolver is used, it may be blocked by Spamhaus and return a
'non-existent domain' (NXDOMAIN), and soon will start to return an error code:

```text
Aug  3 10:15:40 mail01 postfix/smtpd[23645]: NOQUEUE: reject: RCPT from sender.example.com[xx.xx.xx.xx]: 554 5.7.1 Service unavailable;
Client host [xx.xx.xx.xx] blocked using zen.spamhaus.org; Error: open resolver; https://www.spamhaus.org/returnc/pub/162.158.148.77;
from=<sender@example.com> to=<recipient@example.com> proto=ESMTP helo=<icinga2.infiniroot.net>
```

To fix this issue, you can register a DQS key [here](https://www.spamhaustech.com/dqs/)
and complete the registration procedure. After you register an account, you can find the DQS key in the "Access" section of
[this page](https://portal.spamhaustech.com/dqs/).

### Rspamd filtering modes

Set `RSPAMD_ENABLE=true` to enable Rspamd. `RSPAMD_MODE` controls how it
handles suspicious mail received on port 25.

* `enforce` (default) applies spam and DMARC actions, including automatic
  quarantine at a score of 15. Only this mode uses `RSPAMD_GREYLIST_ENABLE`.
* `tag` flags suspected spam for forwarding. At the `add_header` threshold
  (6 by default), Rspamd adds `X-AnonAddy-Spam: Yes`. To make the flag visible
  in your inbox, choose a banner or subject prefix in addy.io under
  **Settings > General > Spam / DMARC Warning**.
* `observe` records scores without adding a spam flag.

Both `tag` and `observe` disable greylisting, score-based rejection and
automatic quarantine. DMARC failures can still trigger a warning, but the
sender's DMARC policy no longer forces rejection or spam marking.

All modes retain the inbound DMARC check required for alias replies and
sending. Explicit sender blocks, user rules and Postfix restrictions still
apply. An unsupported mode stops startup when Rspamd is enabled.

When addy.io submits mail on `127.0.0.1:10025`, the bundled Rspamd skips
spam filtering while keeping DKIM and ARC signing where configured. These
submissions still appear in the scan history.

## Contributing

Want to contribute? Awesome! The most basic way to show your support is to star
the project, or to raise issues. You can also support this project by [**becoming a sponsor on GitHub**](https://github.com/sponsors/crazy-max)
or by making a [PayPal donation](https://www.paypal.me/crazyws) to ensure this
journey continues indefinitely!

Thanks again for your support, it is much appreciated! :pray:

## License

MIT. See `LICENSE` for more details.
