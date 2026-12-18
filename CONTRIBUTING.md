# Contributing

Thanks for helping. The most useful contributions are reproducible bug reports and documentation
fixes; the image itself is intentionally small.

## Repository layout

| Path | Purpose |
|------|---------|
| `Dockerfile` | Downloads Sendy (download link as a build secret), installs the base image, extensions and supercronic |
| `includes/config.php` | Maps the container's environment onto Sendy's configuration |
| `entrypoint.d/` | Startup validation before the web server |
| `s6-rc.d/`, `user-bundles.d/` | s6 services, including supercronic |
| `sendy.crontab` | Background job schedule |
| `examples/` | Compose files used by the documentation |
| `docs/` | User documentation |
| `.github/scripts/check-docs.sh` | Documentation checks run in CI |

## Building the image

A Sendy license is required. Sendy no longer serves downloads from a license key: request a
download link at <https://sendy.co/get-updated> with the email address you purchased Sendy with.
Those links are single-use and expire after 7 days, so download the archive once per build.

```bash
git clone https://github.com/marcelorodrigo/sendy.git
cd sendy

export SENDY_ARCHIVE_URL='the_download_link_from_the_email'
export SENDY_VERSION=7.1.9   # the version the link downloads

bash .github/scripts/download-sendy.sh sendy.zip

docker build \
  --build-arg SENDY_VERSION="${SENDY_VERSION}" \
  --secret id=SENDY_ARCHIVE_FILE,src=sendy.zip \
  -t "my-sendy:${SENDY_VERSION}" .
```

The download script refuses to continue if the archive's filename reports a version other than the
requested one. Current version: <https://gateway.sendy.co/version-checker>. Never commit a download
link or `sendy.zip`, and never pass the link as a build argument — build arguments end up in image
history, build secrets do not.

### Publishing a release from CI

Only manual builds are possible while Sendy requires an emailed link. Update the repository secret
with a fresh link, then dispatch the build:

```bash
gh secret set SENDY_ARCHIVE_URL --body 'the_download_link_from_the_email'

# build the current release and move latest
gh workflow run check-sendy-release.yml

# or build a specific version tag, optionally keeping latest where it is
gh workflow run build-and-push.yml -f version=7.1.9
gh workflow run build-and-push.yml -f version=7.1.9 -f update_latest=false
```

The link is kept in a secret rather than a dispatch input so it is never shown in the run page or
logs. Because the link is single-use, the workflow downloads the archive once in a `prepare` job
and both architectures build from that staged copy. It expires after 7 days and is consumed by a
single download (a repeat request returns HTTP 410), so the link must be for the version being
built — the build warns when that version is not the current release, and the archive's filename
fails the build on a mismatch.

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
that the example Compose files are valid. The same script runs on pull requests; CI also builds both
architectures and boots the container.

## Pull requests

- One concern per pull request; keep packaging changes and documentation changes apart unless the
  documentation exists to describe the packaging change.
- Describe what breaks for an existing installation, if anything, and add it to
  [the image change list](docs/upgrading.md#what-changed-in-this-image).
- Docker behaviour is best verified by building and running, not by reading: the smoke test in
  `.github/workflows/pr-build.yml` is a good description of what "working" means.

## Reporting a bug

Include the image tag or digest, how you run it (Compose, `docker run`, orchestrator), the last 200
log lines, and what you expected instead. Redact passwords and license keys.
