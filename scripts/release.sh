#!/usr/bin/env bash
# Builds and publishes a Sendy release from a locally downloaded archive.
#
# Usage: scripts/release.sh [VERSION] [--latest|--no-latest] [--skip-smoke]
#
# Save the zip from the https://sendy.co/get-updated email as
# downloaded/sendy-VERSION.zip, for example downloaded/sendy-7.2.zip.
# VERSION can be omitted when downloaded/ holds exactly one archive.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="marcelorodrigo/sendy"
BUILDER="sendy-builder"
DOWNLOAD_DIR="downloaded"

VERSION=""
LATEST=""
SKIP_SMOKE=false
for arg in "$@"; do
  case "${arg}" in
    --latest) LATEST=true ;;
    --no-latest) LATEST=false ;;
    --skip-smoke) SKIP_SMOKE=true ;;
    -*) echo "Unknown option: ${arg}" >&2; exit 2 ;;
    *)
      if [ -n "${VERSION}" ]; then
        echo "Only one VERSION can be given." >&2
        exit 2
      fi
      VERSION="${arg}"
      ;;
  esac
done

if [ -z "${VERSION}" ]; then
  shopt -s nullglob
  zips=("${DOWNLOAD_DIR}"/sendy-*.zip)
  if [ "${#zips[@]}" -ne 1 ]; then
    echo "Usage: scripts/release.sh [VERSION] [--latest|--no-latest] [--skip-smoke]" >&2
    echo "Save the zip from https://sendy.co/get-updated as ${DOWNLOAD_DIR}/sendy-VERSION.zip (e.g. ${DOWNLOAD_DIR}/sendy-7.2.zip)." >&2
    if [ "${#zips[@]}" -gt 1 ]; then
      echo "Found multiple archives; pass VERSION to pick one:" >&2
      printf '  %s\n' "${zips[@]}" >&2
    fi
    exit 2
  fi
  VERSION=$(basename "${zips[0]}" .zip)
  VERSION="${VERSION#sendy-}"
fi

if [[ ! "${VERSION}" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
  echo "VERSION must be a Sendy version like 7.2 or 7.2.0, got '${VERSION}'." >&2
  exit 2
fi

ARCHIVE="${DOWNLOAD_DIR}/sendy-${VERSION}.zip"
if [ ! -s "${ARCHIVE}" ]; then
  echo "ERROR: ${ARCHIVE} not found." >&2
  echo "Save the download from https://sendy.co/get-updated as ${ARCHIVE}." >&2
  ls "${DOWNLOAD_DIR}" >&2 2>/dev/null || true
  exit 1
fi

if ! unzip -t "${ARCHIVE}" >/dev/null 2>&1; then
  echo "ERROR: ${ARCHIVE} is not a valid ZIP archive." >&2
  exit 1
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
