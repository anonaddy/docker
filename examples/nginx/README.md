# Prerequisites

Read [self-hosting docs](https://addy.io/self-hosting/)

## Let's Encrypt

Generate your certificates and make note of where they are stored. if you use
certbot, they are generally in `/etc/letsencrypt/live`.

## Generate strong dhparam

```sh
sudo openssl dhparam -out dhparam.pem 4096
```

## Configure mounts for nginx

The `compose.yml` may need some adjusting to properly mount your specific
let's encrypt and dhparam certs.

## Rspamd web ui

Set a unique `RSPAMD_WEB_PASSWORD` in `addy.env` to make the dashboard
available through nginx. Leave it empty to keep the controller on loopback.
If you disable Rspamd entirely, remove the `/rspamd` proxy block from
`nginx/templates/default.conf.template`.
