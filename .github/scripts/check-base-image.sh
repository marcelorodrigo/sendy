#!/usr/bin/env bash
#
# Base image checks: the pinned tag, the OCI labels that describe it, and the
# documentation that repeats it must all agree. Runs without secrets, so it also
# covers pull requests whose build cannot run (Dependabot).
#
#   1. the final stage inherits from an exact serversideup/php release tag
#   2. the image labels name that same tag and the same PHP version
#   3. the docs and the README name that same PHP version
#   4. with CHECK_REMOTE=1, the pinned tag exists in the registry
#
# Usage: bash .github/scripts/check-base-image.sh
set -euo pipefail

cd "$(dirname "$0")/../.."

errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT

fail() {
  echo "::error::$*" >&2
  echo "  $*" >>"$errors"
}

echo "==> Checking the pinned base image"
from_ref="$(grep -E '^FROM +serversideup/php:' Dockerfile | tail -n1 | awk '{print $2}')"
if [ -z "$from_ref" ]; then
  fail "Dockerfile: no 'FROM serversideup/php:<tag>' line found"
  echo "Base image check failed." >&2
  exit 1
fi
tag="${from_ref#serversideup/php:}"

# A pinned release tag looks like 8.6-fpm-apache-v5.2.4. A floating tag such as
# 8.6-fpm-apache is rebuilt in place, so what shipped yesterday is not what
# ships tomorrow, and nothing here can detect that quietly.
case "$tag" in
  *-v[0-9]*.[0-9]*.[0-9]*) ;;
  *) fail "Dockerfile: base image '${tag}' is not pinned to a release tag (expected <php>-<variation>-v<release>)" ;;
esac

case "$tag" in
  *-fpm-apache-*) ;;
  *) fail "Dockerfile: base image '${tag}' is not an fpm-apache variation" ;;
esac

php_version="${tag%%-*}"
echo "    tag: ${tag} (PHP ${php_version})"

echo "==> Checking the OCI labels agree with the pin"
if ! grep -q "org.opencontainers.image.base.name=\"docker.io/serversideup/php:${tag}\"" Dockerfile; then
  actual="$(grep -oE 'org.opencontainers.image.base.name="[^"]*"' Dockerfile | head -n1)"
  fail "Dockerfile: org.opencontainers.image.base.name does not match the pinned tag ${tag} (found: ${actual:-none})"
fi

if ! grep -qE "org.opencontainers.image.description=\"[^\"]* on PHP ${php_version}" Dockerfile; then
  fail "Dockerfile: org.opencontainers.image.description does not mention PHP ${php_version}"
fi

echo "==> Checking the documentation agrees with the pin"
if ! grep -qE "^\| Base image \| \`serversideup/php:${php_version}-fpm-apache\`" docs/reference.md; then
  fail "docs/reference.md: base image row does not name serversideup/php:${php_version}-fpm-apache"
fi
if ! grep -qE "^\| PHP \| ${php_version}," docs/reference.md; then
  fail "docs/reference.md: PHP row does not name ${php_version}"
fi
if ! grep -q "PHP ${php_version} with opcache enabled" README.md; then
  fail "README.md: 'Latest PHP' bullet does not name ${php_version}"
fi

# Stale mentions are the failure this check exists for: a bump that updates the
# FROM line and leaves the labels and prose on the old version. Only PHP is
# matched, so other version numbers (MySQL, Sendy) are ignored.
echo "==> Checking for stale PHP versions"
old_versions="$(grep -rhoE '(PHP |php:)[0-9]+\.[0-9]+' Dockerfile README.md docs/reference.md \
  | grep -oE '[0-9]+\.[0-9]+' \
  | sort -u | grep -vx "${php_version}" || true)"
for stale in $old_versions; do
  fail "PHP ${stale} is still referenced in Dockerfile, README.md or docs/reference.md while the base image is ${php_version}"
done

if [ "${CHECK_REMOTE:-0}" = "1" ]; then
  echo "==> Checking the tag exists in the registry"
  if command -v docker >/dev/null 2>&1; then
    if ! docker buildx imagetools inspect "docker.io/serversideup/php:${tag}" >/dev/null 2>&1; then
      fail "serversideup/php:${tag} could not be resolved from the registry"
    fi
  else
    echo "    skipped: docker not available" >&2
  fi
fi

if [ -s "$errors" ]; then
  echo "Base image check failed with $(wc -l <"$errors" | tr -d ' ') error(s)." >&2
  exit 1
fi
echo "All base image checks passed."
