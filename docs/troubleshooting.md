# Troubleshooting

Find the symptom, then the page that owns the fix.

## The container exits immediately

Read the last lines of the log; the entrypoint names what is missing.

```bash
docker compose logs --tail 20 sendy
```

```
🛑 ERROR (2-sendy-validation.sh): Missing required environment variables: MYSQL_HOST MYSQL_PASSWORD
```

`SENDY_URL`, `MYSQL_HOST`, `MYSQL_USER` and `MYSQL_PASSWORD` must all be non-empty. A variable set
to `""` counts as missing. See [Reference](reference.md#environment-variables).

## Database connection failures

| Log message | Cause |
|-------------|-------|
| `php_network_getaddresses: getaddrinfo failed` | `MYSQL_HOST` is not resolvable from the container. Wrong service name, or the containers are on different networks. |
| `Connection refused` | Nothing listens on that host and port. The database container may still be starting, or MySQL listens on `127.0.0.1` only. |
| `Access denied for user ...` | Wrong `MYSQL_USER` or `MYSQL_PASSWORD`, or the user is not allowed from this host (`'sendy'@'%'` vs `'sendy'@'localhost'`). |
| `Unknown database 'sendy'` | The database does not exist yet, or `MYSQL_DATABASE` is misspelled. |
| `SSL connection error` | A managed database requires TLS; this image forwards no TLS settings. Use a connection that permits plaintext. |

Check the network path first, then the credentials:

```bash
docker compose exec sendy sh -c 'php -r "var_dump(@fsockopen(getenv(\"MYSQL_HOST\"), (int)(getenv(\"MYSQL_PORT\") ?: 3306), \$e, \$s, 5));"'
```

Details and grant examples: [Existing database](existing-database.md).

## `Invalid license or domain` in the installer

`SENDY_URL` does not match the domain registered to your license. Check the scheme (`https://`),
the subdomain, and the absence of a trailing slash or path. The same message appears when the
license is not entitled to the version inside the image — Sendy's download endpoint serves the
latest version a license allows, so an outdated license needs an upgrade before the newer image
can be installed.

## The installer does not appear

If the database already contains Sendy tables, Sendy sends you to the login page instead. That is
correct behaviour, not a failed install. If you expected a fresh install, you are pointing at the
wrong database. If the message is `Use a new database instead`, the database holds some Sendy
tables but not all — use an empty database.

## The database is empty after I opened the site

The installer only runs when you click **Install now** at `/_install.php` and the license check
passes. Until then nothing is written.

## Uploads fail or logos disappear after a restart

| Symptom | Cause |
|---------|-------|
| Upload succeeds, file is gone after `docker compose up -d` | No volume is mounted at `/var/www/html/uploads`. See [Reference](reference.md#volumes-and-paths). |
| `Permission denied` when uploading | A host directory is mounted and not writable by `33:33`. Run `sudo chown -R 33:33 ./uploads`. |
| 413 or a generic error on large imports | A reverse proxy in front has a small body limit. Raise `client_max_body_size` (nginx). |

## Background jobs seem not to run

Symptoms: scheduled campaigns stay `draft`, autoresponders never fire, CSV imports never process.

```bash
docker compose exec sendy /command/s6-svstat /run/service/supercronic
docker compose exec sendy /usr/local/bin/supercronic -test /etc/sendy.crontab
docker compose logs sendy | grep -i -E 'scheduled|autoresponder|import-csv'
```

If you replaced `/etc/sendy.crontab`, an invalid file stops the service. Restore the original or fix
the syntax. See [Background jobs](background-jobs.md).

## Visitors' IP addresses are wrong

Sendy stores the client IP with each subscriber. Behind a proxy you see the proxy's address unless
`TRUSTED_PROXY` matches the proxy: `local` for your own Traefik/Caddy/nginx, `cloudflare` for
Cloudflare, `sucuri` for Sucuri, `off` when reached directly. The full matrix is in
[Reverse proxy](reverse-proxy.md#trusted_proxy).

## HTTPS does not work

Publishing `443:8443` is not enough: the container serves plain HTTP on `8443` until `SSL_MODE` is
`mixed` or `full`. The recommended setup terminates TLS in a reverse proxy; both are covered in
[Reverse proxy](reverse-proxy.md).

## Redirect loop after login, or links with the wrong host

`SENDY_URL` must be the exact public URL, including scheme, and it is baked into links in mail.
Changing it after the install leaves stored values behind; change it in Sendy's settings as well.
Behind HTTPS, an `SENDY_URL` of `http://` causes a redirect loop.

## The site is slow after an upgrade

Sendy runs its database migrations on the first authenticated page load after a version change,
and MySQL builds indexes. Minutes are normal on large installations. Do not restart the container
while this runs. See [Upgrading](upgrading.md).

## Collecting information for an issue

```bash
docker compose ps
docker inspect --format '{{json .Config.Image}} {{index .Config.Labels "org.opencontainers.image.version"}}' $(docker compose ps -q sendy)
docker compose logs --tail 200 sendy > sendy.log
docker compose exec sendy /command/s6-svstat /run/service/apache2 /run/service/php-fpm /run/service/supercronic
```

Never paste database passwords, your Sendy license key, or the contents of `includes/config.php`
from a non-Docker installation into an issue.

## Still stuck?

- [Reference](reference.md) for defaults and paths.
- [Upgrading](upgrading.md) and [Backups](backups.md) if a change broke something.
- [Sendy's own documentation](https://sendy.co/get-started?ref=AQhuL) for anything inside the admin
  UI: sending, lists, campaigns.
- [Open an issue](https://github.com/marcelorodrigo/sendy/issues) with the information above.
