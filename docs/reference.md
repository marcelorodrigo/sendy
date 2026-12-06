# Reference

Everything the image accepts, exposes and contains.

## Environment variables

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `SENDY_URL` | Yes | — | Public URL of the installation, without a trailing slash, including the scheme. Must match the domain the license is registered to. Becomes Sendy's `APP_PATH`. |
| `MYSQL_HOST` | Yes | `mysql` | Database hostname. Validation fails when empty; the fallback only applies if the variable is unset. |
| `MYSQL_USER` | Yes | — | Database user. |
| `MYSQL_PASSWORD` | Yes | — | Database password. |
| `MYSQL_DATABASE` | No | `sendy` | Database name. |
| `MYSQL_PORT` | No | `3306` | Database port. |
| `MYSQL_CHARSET` | No | `utf8mb4` | Database character set. Set to `utf16` for Chinese or Vietnamese data. |
| `SENDY_COOKIE_DOMAIN` | No | empty | Cookie domain. Rarely needs changing. |

Only these connection settings reach MySQL: host, port, user, password, database and charset.
TLS options, Unix sockets and failover host lists are not exposed.

`SENDY_URL`, `MYSQL_HOST`, `MYSQL_USER` and `MYSQL_PASSWORD` are validated by
`entrypoint.d/2-sendy-validation.sh`; the four are read by `includes/config.php`, which maps all
of the variables above onto Sendy's own configuration file.

### Base image variables

The image is built on `serversideup/php` and inherits its variables, which are documented by that
project. The two that matter most here:

| Variable | Default | Description |
|----------|---------|-------------|
| `TRUSTED_PROXY` | `cloudflare` | Which proxies to trust for the client IP: `cloudflare`, `sucuri`, `local` or `off`. See [Reverse proxy](reverse-proxy.md#trusted_proxy). |
| `SSL_MODE` | `off` | `off` serves HTTP on `8080`, `mixed` adds HTTPS on `8443`, `full` redirects `8080` to HTTPS. See [Terminating HTTPS inside the container](reverse-proxy.md#terminating-https-inside-the-container). |
| `TZ` | UTC | Time zone for log timestamps and the job schedule. |

## Ports

| Port | Protocol | Description |
|------|----------|-------------|
| `8080` | HTTP | Apache, the only port you normally publish. |
| `8443` | HTTPS | Only serves TLS when `SSL_MODE` is `mixed` or `full`; otherwise it is plain HTTP. |
| `9000` | — | Exposed by the base image for PHP-FPM; not listening in this variation. |

The container runs as `www-data` (uid/gid `33`) and cannot bind ports below 1024.

## Volumes and paths

| Path | Volume | Contents |
|------|--------|----------|
| `/var/www/html/uploads` | `sendy_uploads` | Brand assets, logos, CSV files, attachments. Written by the app. |
| `/var/www/html/locale` | optional | Translations. See [Translations](translations.md). |
| `/var/www/html/includes/config.php` | — | Generated from the environment at image build; do not edit it, edit the environment. |
| `/etc/sendy.crontab` | optional | Job schedule. See [Background jobs](background-jobs.md). |

Both paths are declared as volumes in the image, so an unnamed container gets an anonymous volume
for each. Mount a named volume or a host directory (writable by `33:33`) so uploads survive
`docker rm`.

The application also writes to `/tmp` (SNS certificate cache, PHPMailer scratch files). The image
makes it world-writable; nothing needs to be mounted.

## Health check

The image inherits a health check from the base image:

```
curl --insecure --silent --location --show-error --fail \
  http://localhost:8080/healthcheck
```

It runs every 10 seconds, with a 60 second start period and 3 retries, and is what
`docker ps` reports as `healthy`. `/healthcheck` is served by the base image, not by Sendy: it
confirms Apache and PHP-FPM answer, not that the database is reachable.

```bash
docker compose ps                    # STATUS column shows healthy/unhealthy
docker inspect --format '{{json .State.Health}}' $(docker compose ps -q sendy)
```

## Image contents

| Component | Version |
|-----------|---------|
| Base image | `serversideup/php:8.5-fpm-apache` |
| PHP | 8.5, with `opcache` enabled and `gettext` + `calendar` compiled in |
| Web server | Apache with `mod_rewrite` and `.htaccess` support, PHP-FPM behind it |
| Init | s6 overlay, supervising Apache, PHP-FPM and supercronic |
| Scheduler | supercronic |
| Sendy | The release matching the image tag |

Logs go to stdout and stderr: `docker compose logs -f sendy`.

## Image tags

| Tag | Description |
|-----|-------------|
| `latest` | The current Sendy release. |
| `X.Y.Z` | The image containing Sendy `X.Y.Z`. |

The tag always equals the Sendy version inside. Pin a digest (`@sha256:...`) for reproducibility,
since a tag can be republished. Only the current release is published, because sendy.co only
serves the latest version a license is entitled to.

The image carries OCI labels, so the version and source commit are inspectable:

```bash
docker inspect --format '{{json .Config.Labels}}' marcelorodrigo/sendy:latest | jq
```

## Where each setting is defined

| Setting | File |
|---------|------|
| Environment variables → Sendy configuration | `includes/config.php` |
| Required variable validation | `entrypoint.d/2-sendy-validation.sh` |
| Job schedule | `sendy.crontab` |
| S6 services | `s6-rc.d/`, `user-bundles.d/` |
| Image build, Sendy download and labels | `Dockerfile` |

Contributor instructions, including how the documentation is checked: [CONTRIBUTING.md](../CONTRIBUTING.md).
