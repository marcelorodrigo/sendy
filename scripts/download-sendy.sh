#!/usr/bin/env bash
# Downloads and validates the Sendy release archive using a download link.
#
# Usage:
#   SENDY_ARCHIVE_URL='<link from email>' SENDY_VERSION=X.Y.Z \
#     scripts/download-sendy.sh [sendy.zip]
#
# Sendy's emailed download links are single-use and expire after 7 days, so
# fetch the archive once and share the file. The URL is never printed.
set -euo pipefail

OUT="${1:-sendy.zip}"
HEADERS="$(mktemp)"
KEEP_OUT=false
cleanup() {
  rm -f "$HEADERS"
  [ "$KEEP_OUT" = true ] || rm -f "$OUT"
}
trap cleanup EXIT

report_failure() {
  echo "--- response headers (safe subset) ---" >&2
  grep -iE '^(content-type|content-length|content-disposition):' "$HEADERS" >&2 || true
  echo "--- First 200 bytes of the downloaded body (non-printables shown as '.') ---" >&2
  head -c 200 "$OUT" 2>/dev/null | tr -c '[:print:]\n' '.' >&2 || true
  echo "" >&2
}

if [ -z "${SENDY_VERSION:-}" ]; then
  echo "ERROR: SENDY_VERSION is required." >&2
  exit 1
fi
if [ -z "${SENDY_ARCHIVE_URL:-}" ]; then
  echo "ERROR: SENDY_ARCHIVE_URL is required." >&2
  echo "Get a download link at https://sendy.co/get-updated and set it in SENDY_ARCHIVE_URL." >&2
  exit 1
fi

echo "Downloading Sendy (expecting version ${SENDY_VERSION})..."
# No --retry-all-errors: a 4xx means the link has expired or was already used.
if ! curl -fsSL --retry 3 --retry-delay 5 -D "$HEADERS" -o "$OUT" "$SENDY_ARCHIVE_URL"; then
  echo "ERROR: Failed to download Sendy. Please verify:" >&2
  echo "  - The link has not expired or been used already (Sendy links are single-use, valid 7 days)" >&2
  echo "  - Network connectivity to the download host" >&2
  exit 1
fi

echo "Validating download..."
RESPONSE_TYPE=$(grep -i '^content-type:' "$HEADERS" | tail -n1 | sed 's/^[^:]*:[[:space:]]*//; s/\r$//' || true)
if [ "$RESPONSE_TYPE" != "application/zip" ]; then
  echo "ERROR: The download responded with 'Content-Type: ${RESPONSE_TYPE}', not application/zip." >&2
  echo "This usually means the download link expired or was already used, or the host served" >&2
  echo "an error or challenge page instead of the archive." >&2
  report_failure
  exit 1
fi
if ! unzip -t "$OUT" >/dev/null 2>&1; then
  echo "ERROR: Downloaded file is not a valid ZIP archive." >&2
  echo "This usually means the download link expired or the file" >&2
  echo "was truncated or replaced by an error page." >&2
  report_failure
  exit 1
fi

echo "Verifying downloaded version..."
ACTUAL_VERSION=$(grep -i 'content-disposition' "$HEADERS" | grep -oiE 'sendy-[0-9]+(\.[0-9]+)+' | grep -oE '[0-9]+(\.[0-9]+)+' | head -n1 || true)
if [ -n "$ACTUAL_VERSION" ] && [ "$ACTUAL_VERSION" != "$SENDY_VERSION" ]; then
  echo "ERROR: Version mismatch. Requested '${SENDY_VERSION}' but the archive served is '${ACTUAL_VERSION}'." >&2
  echo "Request a download link for the intended version at https://sendy.co/get-updated." >&2
  exit 1
fi
if [ -z "$ACTUAL_VERSION" ]; then
  echo "Skipping version cross-check: the download response carried no filename in Content-Disposition." >&2
else
  echo "Verified: downloaded version ${ACTUAL_VERSION} matches requested version."
fi

KEEP_OUT=true
echo "Sendy archive saved to ${OUT}."
