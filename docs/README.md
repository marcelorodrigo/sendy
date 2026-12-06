# Sendy Docker documentation

These documents cover **the Docker image only**: running it, connecting a database, storage,
proxying, and upgrades. Configuring Sendy itself — Amazon SES credentials, lists, campaigns,
subscriber flows — is documented by [Sendy](https://sendy.co/get-started?ref=AQhuL). When a page
here reaches the Sendy admin UI, it hands off.

The image follows Sendy's own releases: there is no separate version number, and the image tag
matches the version of Sendy inside it. These documents describe the current release. If you
pinned an older tag, read the documents at the commit that corresponds to it, and take a backup
before upgrading.

## I want to…

| … | Read |
|---|------|
| Install Sendy with a new, empty database | [Fresh install](fresh-install.md) |
| Use a database that already exists | [Existing database](existing-database.md) |
| Move a Sendy installation from a server or VM into Docker | [Migrating to Docker](migrating-from-self-hosted.md) |
| Upgrade to a new Sendy release | [Upgrading](upgrading.md) |
| Back up or restore my installation | [Backups](backups.md) |
| Put Sendy behind a reverse proxy, Cloudflare or HTTPS | [Reverse proxy](reverse-proxy.md) |
| Add or change translations | [Translations](translations.md) |
| Understand what runs in the background | [Background jobs](background-jobs.md) |
| Fix something that is broken | [Troubleshooting](troubleshooting.md) |
| Look up a variable, port, path or default | [Reference](reference.md) |
| Build the image or change the documentation | [CONTRIBUTING.md](../CONTRIBUTING.md) |

## How the pieces fit

Two things run: the Sendy container and a MySQL-compatible database. The container holds the
Sendy application files and runs Apache, PHP-FPM, and the scheduled jobs. The database and the
`uploads` volume hold everything that must survive a new container; everything else can be
replaced at any time by pulling a new image.

That is why upgrades are "replace the container, keep the database and volume", and why backups
always include both.

## Conventions used here

- Commands assume the service is named `sendy` and the database `mysql`, as in the
  [examples](../examples). Substitute your own names.
- Environment variables are written as `MYSQL_HOST` and shown in Compose syntax.
- Named Docker volumes appear in every example. Host directories work too, but must be writable
  by user and group `33`; see [using host directories](backups.md#using-host-directories).
