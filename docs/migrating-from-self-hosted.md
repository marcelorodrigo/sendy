# Migrating from a self-hosted installation

You already run Sendy on a server, VM or shared host, and want to run it from this image instead.
The database moves with you; the application files are replaced by the image.

The point of the exercise is that `uploads/` and the database must arrive together. Everything
else in the old installation is code that the image already ships.

## What survives and what does not

| From the old installation | In Docker |
|---------------------------|-----------|
| The database | Kept. Keep it in place, or dump and restore it. |
| `uploads/` (logos, brand assets, attachments, CSV files) | Copy it into the `sendy_uploads` volume. |
| `locale/` (custom translations) | Copy it into a volume, or bake it in. See [Translations](translations.md). |
| `includes/config.php` values | Re-express as `MYSQL_*`, `SENDY_URL` and `SENDY_COOKIE_DOMAIN` environment variables. |
| Edits to Sendy's own PHP files, CSS or `.htaccess` | **Not carried over.** The image ships its own copy of Sendy; reapply customizations in a derived image. |
| Cron entries | Not needed. The image runs the scheduled jobs itself. See [Background jobs](background-jobs.md). |
| Apache/nginx virtual host, PHP settings | Replaced by the image's configuration. |

Read `includes/config.php` before you decommission anything: it holds the database name, user,
password, and the URL Sendy was installed on. `SENDY_URL` must be that same URL, because Sendy
stores it and uses it to build links.

## Step by step

1. **Back up.** Dump the database and archive `uploads/`. Even when the database stays in place,
   an archive makes the rollback free. See [Backups](backups.md).

2. **Stop the old site.** Stop Apache or PHP-FPM so nothing writes to the database or `uploads/`
   while you copy. Leave the files in place until the new installation is verified.

3. **Copy `uploads/` and `locale/`.** From the old server to the Docker host:

   ```bash
   rsync -a user@old-server:/var/www/sendy/uploads/ ./sendy-uploads/
   rsync -a user@old-server:/var/www/sendy/locale/  ./sendy-locale/
   ```

4. **Create the volume and load it.** The container runs as user and group `33`, so set ownership
   while loading:

   ```bash
   docker volume create sendy_uploads
   docker run --rm \
     -v sendy_uploads:/data \
     -v "$PWD/sendy-uploads:/src:ro" \
     alpine sh -c 'cp -a /src/. /data/ && chown -R 33:33 /data'
   ```

5. **Keep the database, or move it.** If the container can reach the existing database
   (`MYSQL_HOST` is its hostname or IP), do nothing else — that is the simplest path, and no dump
   is needed. If you are also moving the database to another host:

   ```bash
   # On the old server
   mysqldump --single-transaction --default-character-set=utf8mb4 \
     -u sendy -p sendy > sendy.sql

   # On the Docker host, into your database
   mysql -h <host> -u sendy -p sendy < sendy.sql
   ```

   Keep the charset the same on both sides, or accented characters and emoji break in
   subscriber data.

6. **Start the container** with the values from the old `config.php`:

   ```bash
   docker compose up -d && docker compose logs -f sendy
   ```

7. **Verify before you switch DNS.** Open the new installation through the URL in `SENDY_URL`
   (a hosts-file entry works), log in, open a list, open a campaign, check that a subscriber's
   attachment or a brand logo loads.

8. **Switch traffic** by pointing DNS or your reverse proxy at the container, then decommission
   the old installation once a backup has been taken of its final state.

## When the first page load is slow

Sendy runs its own database updates the first time an authenticated page loads after the
application version changes. On a large installation that can take minutes while MySQL builds
indexes. Do not interrupt it and do not restart the container during this; the version marker in
the database is what stops it from running twice.

## Rolling back

Keep the old installation stopped but intact, and keep the database backup, until the new one has
handled real traffic. Rolling back means restarting the old site against a database that Sendy may
already have migrated — in that case restore the dump from step 1 first. See the warning in
[Upgrading](upgrading.md#before-you-upgrade).
