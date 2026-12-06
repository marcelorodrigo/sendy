# Sendy Docker

[![Check out Sendy, a self hosted newsletter app that lets you send emails 100x cheaper via Amazon SES.](https://sendy.co/images/banners/728x90_var2.jpg)](https://sendy.co/?ref=AQhuL)

Run [Sendy](https://sendy.co/?ref=AQhuL) as a Docker container: Apache + PHP-FPM on an
unprivileged user, background jobs included, and configuration through environment variables.

## What is Sendy?

[Sendy](https://sendy.co/?ref=AQhuL) is a self-hosted email newsletter application that lets you send trackable emails via Amazon
Simple Email Service (SES). This makes it possible for you to send authenticated bulk emails at an insanely low price
without sacrificing deliverability.

## Features

- 🏭 **Production Ready**: Apache/PHP image based on ServerSideUp/PHP images
- ⚡ **High Performance**: Fine-tuned for optimal performance with `opcache` optimized for production
- 🔒 **Security**: Runs as non-root user
- 💚 **Health Checks**: Native health check support
- ⚙️ **Easy Configuration**: Simple and intuitive setup
- ☁️ **CloudFlare Support**: Native CloudFlare support with real IP addresses from trusted proxies
- 📊 **Unified Logging**: All logs directed to STDOUT & STDERR for centralized output
- 🔧 **Intelligent Init System**: Apache + FPM + s6 overlay
- ✅ **Validation**: Required configuration validation on start-up to prevent mistakes
- 🌐 **Web Server Features**: `.htaccess` support with `mod_rewrite` enabled
- 📦 **PHP Extensions**: All PHP extensions required by Sendy installed and enabled
- 🚀 **Latest PHP**: PHP 8.6 with opcache enabled
- 💾 **Volume Support**: Support for `/var/www/html/uploads` and `/var/www/html/locale` volumes
- 🌍 **Translations**: Support for custom Sendy translations
- 🏗️ **Multi-Architecture**: `amd64` and `arm64` native support

## Where to start

| Your situation | Start here |
|----------------|------------|
| Empty database, new installation | [Fresh install](docs/fresh-install.md) |
| Database already exists (host, VM or managed service) | [Existing database](docs/existing-database.md) |
| Sendy already runs somewhere, moving it into Docker | [Migrating to Docker](docs/migrating-from-self-hosted.md) |
| Upgrading to a new Sendy release | [Upgrading](docs/upgrading.md) |
| Backing up before you change anything | [Backups](docs/backups.md) |
| Behind a reverse proxy or Cloudflare | [Reverse proxy](docs/reverse-proxy.md) |
| Something is broken | [Troubleshooting](docs/troubleshooting.md) |

You need a Sendy license and a MySQL-compatible database. Every path ends in the same place: the
container runs, `SENDY_URL` points at your licensed domain, and you complete the install in the
browser at `/_install.php` (or land on the login page if the database is already populated).

## Quick start

### With Docker Compose

The smallest setup that works, including a database. Save as `compose.yml` and replace the
passwords and the URL:

```yaml
services:
  sendy:
    image: marcelorodrigo/sendy:latest
    ports:
      - "8080:8080"
    environment:
      SENDY_URL: "https://newsletters.example.com"
      MYSQL_HOST: "mysql"
      MYSQL_USER: "sendy"
      MYSQL_PASSWORD: "change-me"
      MYSQL_DATABASE: "sendy"
    volumes:
      - sendy_uploads:/var/www/html/uploads
    depends_on:
      - mysql

  mysql:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: "change-me-too"
      MYSQL_DATABASE: "sendy"
      MYSQL_USER: "sendy"
      MYSQL_PASSWORD: "change-me"
    volumes:
      - mysql_data:/var/lib/mysql

volumes:
  sendy_uploads:
  mysql_data:
```

```bash
docker compose up -d
docker compose logs -f sendy
```

Then open your `SENDY_URL` and follow the installer.

### With Docker only

Already have a database? Create the uploads volume and start the container:

```bash
docker volume create sendy_uploads

docker run -d --name sendy \
  -e SENDY_URL=https://newsletters.example.com \
  -e MYSQL_HOST=db.example.com \
  -e MYSQL_USER=sendy \
  -e MYSQL_PASSWORD=change-me \
  -e MYSQL_DATABASE=sendy \
  -v sendy_uploads:/var/www/html/uploads \
  -p 8080:8080 \
  marcelorodrigo/sendy:latest
```

The container listens on unprivileged ports: publish `8080` (HTTP) yourself and terminate
TLS in a reverse proxy, or see
[advanced HTTPS inside the container](docs/reverse-proxy.md#terminating-https-inside-the-container).

## Configuration

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `SENDY_URL` | Yes | — | URL of your installation, no trailing slash. Must match the domain your license is registered to. |
| `MYSQL_HOST` | Yes | `mysql` | Database hostname. |
| `MYSQL_USER` | Yes | — | Database user. |
| `MYSQL_PASSWORD` | Yes | — | Database password. |
| `MYSQL_DATABASE` | No | `sendy` | Database name. |
| `MYSQL_PORT` | No | `3306` | Database port. |
| `MYSQL_CHARSET` | No | `utf8mb4` | Database character set; `utf16` for Chinese or Vietnamese data. |
| `SENDY_COOKIE_DOMAIN` | No | empty | Cookie domain. Rarely needs changing. |

Inherited from the base image and worth knowing:

| Variable | Default | Description |
|----------|---------|-------------|
| `TRUSTED_PROXY` | `cloudflare` | Which proxy to trust for the client IP: `cloudflare`, `sucuri`, `local` or `off`. Use `local` behind your own proxy. |
| `SSL_MODE` | `off` | `mixed` adds HTTPS on `8443`, `full` redirects `8080` to HTTPS. Without it, `8443` serves plain HTTP. |
| `TZ` | UTC | Time zone for log timestamps and the job schedule. |

Ports, volumes, paths, the health check and the image contents are listed in the
[reference](docs/reference.md).

## Image tags

| Tag | Description |
|-----|-------------|
| `latest` | The current Sendy release. |
| `X.Y.Z` | The Sendy release with that version number. |

The tag always matches the Sendy version inside the image: `7.1.9` contains Sendy 7.1.9. For
fully reproducible deployments, pin the digest (`marcelorodrigo/sendy@sha256:...`), because a
tag can be republished with different image contents. Only the current release is published,
because Sendy's download endpoint only serves the latest version a license is entitled to.
Browse all tags on [Docker Hub](https://hub.docker.com/r/marcelorodrigo/sendy/tags).

## Documentation

- [Fresh install](docs/fresh-install.md) · [Existing database](docs/existing-database.md) · [Migrating to Docker](docs/migrating-from-self-hosted.md)
- [Upgrading](docs/upgrading.md) · [Backups](docs/backups.md) · [Reverse proxy](docs/reverse-proxy.md)
- [Translations](docs/translations.md) · [Background jobs](docs/background-jobs.md) · [Troubleshooting](docs/troubleshooting.md)
- [Reference](docs/reference.md) · [All documentation](docs/README.md)

These documents cover the Docker image: running it, connecting a database, storage, proxying and
upgrades. Configuring Sendy itself — Amazon SES, lists, campaigns — is documented by
[Sendy](https://sendy.co/get-started?ref=AQhuL).

## Community Contribution

This is a **community maintained Docker image** and is **not an official Sendy product** or endorsed by Sendy.
It is provided _as-is_ for community use.

For official Sendy licensing, support and documentation: please visit [Sendy.co](https://sendy.co/?ref=AQhuL).

## Your data

This project only packages Sendy. Your database and uploaded files are your responsibility:
take a backup before every upgrade and verify that you can restore it. See
[Backups](docs/backups.md).

## License

The Docker packaging in this repository is released under the [MIT License](LICENSE). Sendy
itself is commercial software and requires a valid Sendy license.

## Building your own image

See [CONTRIBUTING.md](CONTRIBUTING.md).
