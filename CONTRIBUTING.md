# Contributing

Thanks for helping. The most useful contributions are reproducible bug reports and documentation
fixes; the image itself is intentionally small.

## Repository layout

| Path | Purpose |
|------|---------|
| `Dockerfile` | Unpacks Sendy (archive as a build secret), installs the base image, extensions and supercronic |
| `includes/config.php` | Maps the container's environment onto Sendy's configuration |
| `entrypoint.d/` | Startup validation before the web server |
| `s6-rc.d/`, `user-bundles.d/` | s6 services, including supercronic |
| `sendy.crontab` | Background job schedule |
| `examples/` | Compose files used by the documentation |
| `docs/` | User documentation |
| `scripts/release.sh` | Builds, smoke-tests and publishes a release from a local archive |
| `scripts/download-sendy.sh` | Downloads and validates the Sendy archive from a download link |
| `scripts/smoke-test.sh` | Boots an image and checks health, config validation and services |
| `.github/scripts/check-docs.sh` | Documentation checks run in CI |

## Building the image

A Sendy license is required. Sendy no longer serves downloads from a license key: request a
download link at <https://sendy.co/get-updated> with the email address you purchased Sendy with.
Those links are single-use and expire after 7 days, so download the archive once per build.

```bash
git clone https://github.com/marcelorodrigo/sendy.git
cd sendy

export SENDY_ARCHIVE_URL='the_download_link_from_the_email'
export SENDY_VERSION=7.2.0   # the version the link downloads
mkdir -p archives

bash scripts/download-sendy.sh "archives/sendy-${SENDY_VERSION}.zip"

docker build \
  --build-arg SENDY_VERSION="${SENDY_VERSION}" \
  --secret "id=SENDY_ARCHIVE_FILE,src=archives/sendy-${SENDY_VERSION}.zip" \
  -t "my-sendy:${SENDY_VERSION}" .
```

The download script refuses to continue if the archive's filename reports a version other than the
requested one. Current version: <https://gateway.sendy.co/version-checker>. Never commit a download
link or `archives/`, and never pass the link as a build argument — build arguments end up in image
history, build secrets do not.

### Publishing a release

Releases are built from your machine. Sendy's emailed links are single-use (a repeat request
returns HTTP 410) and expire after 7 days, so there is no unattended CI download. Keep the archive
in `archives/` (gitignored) so the same version can be rebuilt later without another link.

```bash
# first time: request a fresh link from https://sendy.co/get-updated
export SENDY_ARCHIVE_URL='the_download_link_from_the_email'

# build, smoke-test and push; latest moves only if the version is the current release
scripts/release.sh 7.2.0

# rebuild an existing tag without moving latest
scripts/release.sh 7.1.9 --no-latest

# force latest to move, or skip the local smoke test
scripts/release.sh 7.2.0 --latest
scripts/release.sh 7.2.0 --skip-smoke
```

`release.sh` needs Docker with buildx and a `docker login` that can push to Docker Hub. It builds
`linux/amd64` and `linux/arm64` in one buildx call; on Apple Silicon arm64 is native and amd64 is
emulated (enable Rosetta in Docker Desktop for speed), on Intel the reverse. The script creates a
`docker-container` builder named `sendy-builder` if one does not exist. Its cache grows over time:
prune it with `docker buildx prune -f --builder sendy-builder`, and delete `archives/` when you no
longer need to rebuild old releases.

Run it locally:

```bash
docker run --rm -p 8080:8080 \
  -e SENDY_URL=http://localhost \
  -e MYSQL_HOST=mysql -e MYSQL_USER=sendy \
  -e MYSQL_PASSWORD=changeme -e MYSQL_DATABASE=sendy \
  my-sendy:7.1.9
```

## Changing the documentation

The docs describe the image, not Sendy. Before adding a page, check that it is not
[Sendy's own documentation](https://sendy.co/get-started) to maintain.

Conventions:

- One page per task, named after the task (`upgrading.md`, not `version-management.md`).
- Add new pages to the table in [`docs/README.md`](docs/README.md); an unlinked page is invisible.
- Plain Markdown, relative links only, US English, second person.
- Runnable examples belong in `examples/`; only short illustrative snippets stay inline.
- Never hardcode a Sendy version in prose. `latest` for the current release, `X.Y.Z` as a pattern.
- File names, paths and variables must match `includes/config.php` and the `Dockerfile`; if you add
  an environment variable, add it to `docs/reference.md` and to the README's configuration table in
  the same pull request. The docs check fails otherwise.

## Running the checks

```bash
bash .github/scripts/check-docs.sh
```

It verifies that relative links and their anchors resolve, that every `getenv()` in
`includes/config.php` appears in both `docs/reference.md` and the README's configuration table, and
that the example Compose files are valid. The same script runs on pull requests. The image itself
is verified by `scripts/smoke-test.sh`, which `scripts/release.sh` runs against a host-architecture
build before pushing.

## Pull requests

- One concern per pull request; keep packaging changes and documentation changes apart unless the
  documentation exists to describe the packaging change.
- Describe what breaks for an existing installation, if anything, and add it to
  [the image change list](docs/upgrading.md#what-changed-in-this-image).
- Docker behaviour is best verified by building and running, not by reading: `scripts/smoke-test.sh`
  is a good description of what "working" means.

## Reporting a bug

Include the image tag or digest, how you run it (Compose, `docker run`, orchestrator), the last 200
log lines, and what you expected instead. Redact passwords and license keys.
