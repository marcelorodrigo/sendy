# Backups

Two things hold your data, and they only make sense together: the **database** and the
**`uploads` volume**. A campaign's attachments live in `uploads` and are referenced from the
database, so restoring one without the other leaves broken links and missing images.

`locale` only needs a backup if you changed translations, and then it is usually a few files in
git rather than a volume backup.

## What to back up

| Item | Where | Why |
|------|-------|-----|
| Database | The `mysql` container, or your external database | Lists, subscribers, campaigns, statistics, settings |
| `uploads` | Volume mounted at `/var/www/html/uploads` | Brand assets, logos, CSV files, attachments |
| `locale` | Volume mounted at `/var/www/html/locale` | Only if you customized translations |

## Back up

Set the names to match your installation, then dump both halves:

```bash
# Database (Compose-managed MySQL container)
docker compose exec -T mysql sh -c \
  'exec mysqldump --single-transaction --default-character-set=utf8mb4 \
   -u root -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"' \
  | gzip > "sendy-db-$(date +%F).sql.gz"

# uploads volume
docker run --rm \
  -v sendy_uploads:/data:ro \
  -v "$PWD:/backup" \
  alpine tar czf "/backup/sendy-uploads-$(date +%F).tar.gz" -C /data .

# optional: custom translations
docker run --rm \
  -v sendy_locale:/data:ro \
  -v "$PWD:/backup" \
  alpine tar czf "/backup/sendy-locale-$(date +%F).tar.gz" -C /data .
```

For an external database, replace the first command with a dump against that host:

```bash
mysqldump --single-transaction --default-character-set=utf8mb4 \
  -h db.example.com -u sendy -p sendy | gzip > "sendy-db-$(date +%F).sql.gz"
```

`--single-transaction` gives a consistent dump without locking writes. Keep the charset flag:
without it, accented characters and emoji in subscriber data can be mangled.

## Verify a backup

An unverified backup is a guess. Check that the dump restores and that the archive contains files:

```bash
gunzip -c sendy-db-2025-01-31.sql.gz | head -20      # has CREATE TABLE statements
tar tzf sendy-uploads-2025-01-31.tar.gz | head -20   # has brand/, logos/, ...
```

Once a quarter, restore into a scratch database and start a throwaway container against it. It is
the only way to know the routine works.

## Restore

Stop the Sendy container first, so nothing reads or writes while you restore:

```bash
docker compose stop sendy
```

Database:

```bash
gunzip -c sendy-db-2025-01-31.sql.gz | \
  docker compose exec -T mysql sh -c \
  'exec mysql --default-character-set=utf8mb4 -u root -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"'
```

`uploads` volume (this **replaces** the volume contents):

```bash
docker run --rm \
  -v sendy_uploads:/data \
  -v "$PWD:/backup:ro" \
  alpine sh -c 'rm -rf /data/* && tar xzf /backup/sendy-uploads-2025-01-31.tar.gz -C /data && chown -R 33:33 /data'
```

Then `docker compose up -d sendy` and check that a campaign attachment and a brand logo load.

Ownership matters: the container runs as user and group `33`. Restoring as root without the
`chown` makes `uploads` unwritable and uploads silently fail.

## Using host directories

Instead of named volumes you can bind-mount directories:

```yaml
    volumes:
      - ./uploads:/var/www/html/uploads
      - ./locale:/var/www/html/locale
```

The container does not change ownership of mounted directories at runtime, so the host directory
must be writable by `33:33`:

```bash
sudo chown -R 33:33 ./uploads ./locale
```

Backups then become ordinary file copies (`tar czf uploads.tar.gz -C ./uploads .`). Named volumes
remain the default in these docs because they avoid ownership surprises and are backed up without
depending on where the project lives on disk.

## Automation

A daily dump plus a weekly volume archive is a reasonable starting point. Run it from the host, not
from inside the container:

```bash
# /etc/cron.daily/sendy-backup, or a systemd timer
cd /srv/sendy && ./backup.sh && find /srv/sendy/backups -name 'sendy-*' -mtime +30 -delete
```

Store copies off the Docker host. A backup that lives on the same disk as the database survives
neither a failed disk nor a mistaken `docker volume rm`.

## Before every upgrade

Upgrading Sendy migrates the database forward and the migration is not reversible. Take a fresh
dump and uploads archive first, then follow [Upgrading](upgrading.md).
