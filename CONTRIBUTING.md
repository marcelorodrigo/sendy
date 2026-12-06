# Contributing

Thanks for helping. The most useful contributions are reproducible bug reports and documentation
fixes; the image itself is intentionally small.

## Repository layout

| Path | Purpose |
|------|---------|
| `Dockerfile` | Downloads Sendy (license key as a build secret), installs the base image, extensions and supercronic |
| `includes/config.php` | Maps the container's environment onto Sendy's configuration |
| `entrypoint.d/` | Startup validation before the web server |
| `s6-rc.d/`, `user-bundles.d/` | s6 services, including supercronic |
| `sendy.crontab` | Background job schedule |
| `examples/` | Compose files used by the documentation |
| `docs/` | User documentation |
| `.github/scripts/check-docs.sh` | Documentation checks run in CI |
| `.github/scripts/check-base-image.sh` | Base image pin, labels and version checks run in CI |

## Building the image

A Sendy license is required: the build downloads the release from sendy.co using the license key,
and it refuses to continue if the downloaded version does not match the requested one.

```bash
git clone https://github.com/marcelorodrigo/sendy.git
cd sendy

export SENDY_LICENSE_KEY=your_license_key_here
export SENDY_VERSION=7.1.9   # must be the version your license currently downloads

docker build \
  --build-arg SENDY_VERSION="${SENDY_VERSION}" \
  --secret id=SENDY_LICENSE_KEY,env=SENDY_LICENSE_KEY \
  -t "my-sendy:${SENDY_VERSION}" .
```

Current version: <https://gateway.sendy.co/version-checker>. Never commit a license key, and never
pass it as a build argument — build arguments end up in image history, build secrets do not.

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
bash .github/scripts/check-base-image.sh
```

`check-docs.sh` verifies that relative links and their anchors resolve, that every `getenv()` in
`includes/config.php` appears in both `docs/reference.md` and the README's configuration table, and
that the example Compose files are valid.

`check-base-image.sh` verifies that the pinned base image, its OCI labels, the README and
`docs/reference.md` all name the same PHP version, and that no stale one is left behind. It needs no
license key, so it runs on every pull request, including Dependabot's. Set `CHECK_REMOTE=1` to also
confirm the pinned tag resolves in the registry.

The same scripts run on pull requests; CI also builds both architectures and boots the container.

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
