# Upgrading

The image follows Sendy's releases: upgrade by pulling a newer tag. There is no upgrade script,
no file copying, and no version of your own to manage.

## Before you upgrade

> **Take a backup first, and verify it.** Sendy migrates its own database the first time an
> authenticated page loads after the version changes. That migration only goes forward: a
> database that has been migrated cannot be used by an older Sendy, so rolling the image back is
> not enough. The only reliable way back is the database dump you took before the upgrade.
>
> This project only packages Sendy. Your database and uploads are your responsibility.
> See [Backups](backups.md).

1. Dump the database and archive the `uploads` volume:
   ```bash
   docker compose exec -T mysql sh -c \
     'exec mysqldump --single-transaction --default-character-set=utf8mb4 \
      -u root -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"' > backup.sql
   ```
   Full commands, including the volume archive: [Backups](backups.md).
2. Note the tag or digest you are running now, so you can describe a rollback precisely:
   ```bash
   docker inspect -f '{{index .Config.Labels "org.opencontainers.image.version"}}' $(docker compose ps -q sendy)
   ```

## What changed in this image

Changes to the packaging rather than to Sendy. Newest first.

| Change | Action |
|--------|--------|
| The base image moved to PHP 8.6. Sendy itself is unchanged. | Nothing: no configuration changes, and the database does not migrate again. As after any upgrade, send one test campaign. |
| The base image fixes a `fpm-apache` security hole ([GHSA-rvhf-q83r-h97r](https://github.com/serversideup/docker-php/security/advisories/GHSA-rvhf-q83r-h97r)): any URL starting with `/healthcheck/` ran the rest of the path as a PHP file, by absolute path, skipping the document root and `.htaccess`. | Nothing; this image includes the fix. Pull it if you run an earlier tag. |
| The container publishes HTTP on `8080` and HTTPS on `8443`; earlier documentation also mapped `443:8443` although the image serves plain HTTP there unless `SSL_MODE` is set. | Publish `8080` only and terminate TLS in a reverse proxy, or set `SSL_MODE` explicitly. See [Reverse proxy](reverse-proxy.md). |
| `TRUSTED_PROXY` defaults to `cloudflare`. | Behind your own proxy, set `TRUSTED_PROXY=local`, or Sendy records the proxy's IP instead of the visitor's. |
| `locale` is a declared volume. | Mount it if you use custom translations, or the container's own copy is used. |
| Sendy files are baked into the image at build time. | Do not edit files inside a running container; changes disappear with the next container. |

Sendy's own release notes, including database and licensing changes, are on
[sendy.co/get-updated](https://sendy.co/get-updated?ref=AQhuL). Read them before a major version
jump: some upgrades require a paid license upgrade before the download is served.

## Upgrade

1. Back up, as above.
2. Pull the new image:
   ```bash
   docker compose pull sendy
   ```
3. Recreate only the Sendy container; the database keeps running:
   ```bash
   docker compose up -d sendy
   docker compose logs -f sendy
   ```
   If you run without Compose, stop and remove the container, then `docker run` it again with the
   same volumes and environment. `docker rm` does not remove named volumes.
4. Open Sendy and log in. The first authenticated page load applies Sendy's database migrations
   and can take minutes on a large installation. Watch the log for PHP errors; do not restart the
   container while it works.
5. Send a test campaign and open a subscriber record, so both the sending path and the database
   are exercised.

## Pinning a version

`latest` moves whenever a new Sendy release is published. To decide when to upgrade, pin the tag
or, better, the digest:

```yaml
services:
  sendy:
    image: marcelorodrigo/sendy:7.1.9
    # or: marcelorodrigo/sendy@sha256:...
```

The tag is the Sendy version inside the image. Pin only versions that sendy.co still serves to
your license: older releases are not rebuilt, and their tags were published while they were
current.

## If something goes wrong

1. Stop the container so it cannot write to the database:
   ```bash
   docker compose stop sendy
   ```
2. Restore the database dump taken in step 1. See [Restoring](backups.md#restore).
3. Start the previous tag by pinning it in `compose.yml`, then `docker compose up -d sendy`.
4. Check the logs and [Troubleshooting](troubleshooting.md). The application files come from the
   image, so a broken file is never the cause; environment, database and volumes are.

If the restore itself is in doubt, restore into a scratch database and point a second container at
it before touching the real one.
