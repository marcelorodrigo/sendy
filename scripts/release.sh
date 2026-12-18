#!/usr/bin/env bash
# Builds and publishes a Sendy release from a locally held archive.
#
# Usage: scripts/release.sh VERSION [--latest|--no-latest] [--skip-smoke]
#
# The archive is read from archives/sendy-VERSION.zip. If it is missing, it is
# downloaded once from SENDY_ARCHIVE_URL (a single-use link from
# https://sendy.co/get-updated) and kept there, so the release can be rebuilt
# later without another link.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="marcelorodrigo/sendy"
BUILDER="sendy-builder"

VERSION="${1:-}"
if [[ ! "${VERSION}" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
  echo "Usage: scripts/release.sh VERSION [--latest|--no-latest] [--skip-smoke]" >&2
  echo "VERSION must be a Sendy version like 7.2.0 or 7.2." >&2
  exit 2
fi
shift

LATEST=""
SKIP_SMOKE=false
for arg in "$@"; do
  case "${arg}" in
    --latest) LATEST=true ;;
    --no-latest) LATEST=false ;;
    --skip-smoke) SKIP_SMOKE=true ;;
    *) echo "Unknown option: ${arg}" >&2; exit 2 ;;
  esac
done

ARCHIVE="archives/sendy-${VERSION}.zip"
if [ ! -s "${ARCHIVE}" ]; then
  : "${SENDY_ARCHIVE_URL:?Set SENDY_ARCHIVE_URL to a download link from https://sendy.co/get-updated}"
  mkdir -p archives
  if ! SENDY_VERSION="${VERSION}" SENDY_ARCHIVE_URL="${SENDY_ARCHIVE_URL}" \
      bash scripts/download-sendy.sh "${ARCHIVE}"; then
    exit 1
  fi
else
  echo "Using saved archive ${ARCHIVE}."
fi

CURRENT_VERSION=$(curl -fsSL --connect-timeout 10 --max-time 30 --retry 3 --retry-delay 5 \
  https://gateway.sendy.co/version-checker || true)
if [ -z "${LATEST}" ]; then
  if [ "${VERSION}" = "${CURRENT_VERSION}" ]; then
    LATEST=true
  else
    LATEST=false
    echo "Note: ${VERSION} is not the current Sendy release (${CURRENT_VERSION:-unknown}); leaving latest untouched (pass --latest to override)."
  fi
fi

REVISION=$(git rev-parse HEAD)
CREATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)

if ! docker buildx inspect "${BUILDER}" >/dev/null 2>&1; then
  docker buildx create --name "${BUILDER}" --driver docker-container >/dev/null
fi

if [ "${SKIP_SMOKE}" = false ]; then
  case "$(uname -m)" in
    x86_64|amd64) HOST_PLATFORM=linux/amd64 ;;
    arm64|aarch64) HOST_PLATFORM=linux/arm64 ;;
    *) echo "ERROR: Unsupported host architecture $(uname -m)." >&2; exit 1 ;;
  esac
  trap 'docker image rm -f sendy:smoke-test >/dev/null 2>&1 || true' EXIT
  echo "Building ${HOST_PLATFORM} for the smoke test..."
  docker buildx build \
    --builder "${BUILDER}" \
    --platform "${HOST_PLATFORM}" \
    --load \
    --tag sendy:smoke-test \
    --build-arg SENDY_VERSION="${VERSION}" \
    --build-arg BUILD_REVISION="${REVISION}" \
    --build-arg BUILD_CREATED="${CREATED}" \
    --secret "id=SENDY_ARCHIVE_FILE,src=${ARCHIVE}" \
    .
  bash scripts/smoke-test.sh sendy:smoke-test
fi

TAGS=(--tag "${IMAGE}:${VERSION}")
if [ "${LATEST}" = true ]; then
  TAGS+=(--tag "${IMAGE}:latest")
fi

echo "Publishing ${IMAGE}:${VERSION}$([ "${LATEST}" = true ] && echo " and ${IMAGE}:latest") for linux/amd64 + linux/arm64..."
docker buildx build \
  --builder "${BUILDER}" \
  --platform linux/amd64,linux/arm64 \
  --push \
  "${TAGS[@]}" \
  --build-arg SENDY_VERSION="${VERSION}" \
  --build-arg BUILD_REVISION="${REVISION}" \
  --build-arg BUILD_CREATED="${CREATED}" \
  --secret "id=SENDY_ARCHIVE_FILE,src=${ARCHIVE}" \
  .
docker buildx imagetools inspect "${IMAGE}:${VERSION}"
