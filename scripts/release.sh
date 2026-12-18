#!/usr/bin/env bash
# Builds and publishes a Sendy release from a locally downloaded archive.
#
# Save the zip from the https://sendy.co/get-updated email as
# downloaded/sendy-VERSION.zip, for example downloaded/sendy-7.2.zip,
# then run this script. It asks for everything it needs on the terminal.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="marcelorodrigo/sendy"
BUILDER="sendy-builder"
DOWNLOAD_DIR="downloaded"

cleanup() { docker image rm -f sendy:smoke-test >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'echo "ERROR: script failed at line ${LINENO}." >&2' ERR

step() { echo; echo "==> $*"; }
fail() { echo "ERROR: $*" >&2; exit 1; }

validate_zip() {
  local file="$1"
  unzip -t "${file}" >/dev/null 2>&1 || fail "${file} is not a valid ZIP archive. Download the file again from https://sendy.co/get-updated."
  unzip -Z1 "${file}" | awk '/^sendy\// { found = 1 } END { exit !found }' || fail "${file} does not contain a sendy/ directory. Is it the Sendy archive?"
}

ask_yes_no() {
  local prompt="$1" default="$2" answer hint
  if [ "${default}" = y ]; then hint="Y/n"; else hint="y/N"; fi
  while true; do
    read -r -p "${prompt} [${hint}] " answer || exit 1
    answer="${answer:-${default}}"
    case "${answer}" in
      y|Y|yes|YES) return 0 ;;
      n|N|no|NO) return 1 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

step "Looking for a downloaded Sendy archive"

shopt -s nullglob
zips=("${DOWNLOAD_DIR}"/sendy-*.zip)
[ "${#zips[@]}" -gt 0 ] || fail "No downloaded/sendy-*.zip found. Save the zip from https://sendy.co/get-updated as downloaded/sendy-VERSION.zip."

if [ "${#zips[@]}" -eq 1 ]; then
  ARCHIVE="${zips[0]}"
  echo "Found ${ARCHIVE}."
else
  echo "Multiple archives found in ${DOWNLOAD_DIR}/:"
  for i in "${!zips[@]}"; do
    echo "  $((i + 1)). $(basename "${zips[$i]}")"
  done
  while true; do
    read -r -p "Select an archive [1-${#zips[@]}]: " choice || exit 1
    if [[ "${choice}" =~ ^[0-9]+$ ]] && [ "${choice}" -ge 1 ] && [ "${choice}" -le "${#zips[@]}" ]; then
      ARCHIVE="${zips[$((choice - 1))]}"
      break
    fi
    echo "Enter a number between 1 and ${#zips[@]}."
  done
fi

VERSION=$(basename "${ARCHIVE}" .zip)
VERSION="${VERSION#sendy-}"
[[ "${VERSION}" =~ ^[0-9]+(\.[0-9]+)+$ ]] || fail "Archive name must be sendy-VERSION.zip with a version like 7.2 or 7.2.0; got '${VERSION}'."

step "Checking archive integrity"
echo "Validating ${ARCHIVE}..."
validate_zip "${ARCHIVE}"
echo "Archive is a valid Sendy zip."

step "Confirm the version to build"
while true; do
  read -r -p "Version to build [${VERSION}]: " input || exit 1
  input="${input:-${VERSION}}"
  if [[ ! "${input}" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
    echo "VERSION must look like 7.2 or 7.2.0."
    continue
  fi
  candidate="${DOWNLOAD_DIR}/sendy-${input}.zip"
  if [ "${input}" = "${VERSION}" ] || [ -s "${candidate}" ]; then
    if [ "${input}" != "${VERSION}" ]; then
      validate_zip "${candidate}"
      ARCHIVE="${candidate}"
      VERSION="${input}"
    fi
    break
  fi
  echo "The archive is named $(basename "${ARCHIVE}") (version ${VERSION}), not ${input}."
  if ask_yes_no "Build version ${input} from ${ARCHIVE} anyway?" n; then
    VERSION="${input}"
    break
  fi
done
echo "Building Sendy version ${VERSION} from ${ARCHIVE}."

CURRENT_VERSION=$(curl -fsSL --connect-timeout 10 --max-time 30 --retry 3 --retry-delay 5 \
  https://gateway.sendy.co/version-checker || true)

if [ "${VERSION}" = "${CURRENT_VERSION}" ]; then
  LATEST_DEFAULT=y
else
  LATEST_DEFAULT=n
  echo "Note: ${VERSION} is not the current Sendy release (${CURRENT_VERSION:-unknown})."
fi
if ask_yes_no "Do you want also to rebuild the latest tag?" "${LATEST_DEFAULT}"; then
  LATEST=true
else
  LATEST=false
fi

if ! docker info >/dev/null 2>&1; then
  fail "Docker is not running. Start Docker Desktop and try again."
fi
if ! docker buildx version >/dev/null 2>&1; then
  fail "docker buildx is not available. Install Docker Desktop with buildx enabled."
fi
if ! docker buildx inspect "${BUILDER}" >/dev/null 2>&1; then
  echo "Creating buildx builder '${BUILDER}'..."
  docker buildx create --name "${BUILDER}" --driver docker-container >/dev/null
fi

REVISION=$(git rev-parse HEAD)
CREATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)

step "Building the host platform image and running the smoke test"
case "$(uname -m)" in
  x86_64|amd64) HOST_PLATFORM=linux/amd64 ;;
  arm64|aarch64) HOST_PLATFORM=linux/arm64 ;;
  *) fail "Unsupported host architecture $(uname -m)." ;;
esac
docker buildx build \
  --builder "${BUILDER}" \
  --platform "${HOST_PLATFORM}" \
  --load \
  --tag sendy:smoke-test \
  --build-arg SENDY_VERSION="${VERSION}" \
  --build-arg SENDY_ARCHIVE="${ARCHIVE}" \
  --build-arg BUILD_REVISION="${REVISION}" \
  --build-arg BUILD_CREATED="${CREATED}" \
  .
bash scripts/smoke-test.sh sendy:smoke-test

if ask_yes_no "Push ${IMAGE}:${VERSION} to Docker Hub?" n; then
  PUSH=true
else
  PUSH=false
fi

TAGS=(--tag "${IMAGE}:${VERSION}")
if [ "${LATEST}" = true ]; then
  TAGS+=(--tag "${IMAGE}:latest")
fi

if [ "${PUSH}" = true ]; then
  step "Building linux/amd64 + linux/arm64 and pushing to Docker Hub"
  echo "Tags: ${IMAGE}:${VERSION}$([ "${LATEST}" = true ] && echo " and ${IMAGE}:latest")"
  docker buildx build \
    --builder "${BUILDER}" \
    --platform linux/amd64,linux/arm64 \
    --push \
    "${TAGS[@]}" \
    --build-arg SENDY_VERSION="${VERSION}" \
    --build-arg SENDY_ARCHIVE="${ARCHIVE}" \
    --build-arg BUILD_REVISION="${REVISION}" \
    --build-arg BUILD_CREATED="${CREATED}" \
    .
  step "Release published"
  docker buildx imagetools inspect "${IMAGE}:${VERSION}"
else
  step "Building linux/amd64 + linux/arm64 without pushing"
  docker buildx build \
    --builder "${BUILDER}" \
    --platform linux/amd64,linux/arm64 \
    --output type=cacheonly \
    "${TAGS[@]}" \
    --build-arg SENDY_VERSION="${VERSION}" \
    --build-arg SENDY_ARCHIVE="${ARCHIVE}" \
    --build-arg BUILD_REVISION="${REVISION}" \
    --build-arg BUILD_CREATED="${CREATED}" \
    .
  echo "Both architectures built (kept in the buildx cache); nothing was pushed."
fi
