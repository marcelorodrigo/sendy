#!/usr/bin/env bash
# Boots a built Sendy image and checks it becomes healthy.
#
# Usage: scripts/smoke-test.sh IMAGE
set -euo pipefail

IMAGE="${1:?Usage: scripts/smoke-test.sh IMAGE}"

echo "Starting container from ${IMAGE} ..."
CONTAINER_ID=$(docker run -d \
  -e SENDY_URL=http://localhost \
  -e MYSQL_HOST=smoke-test-host \
  -e MYSQL_USER=smoke-test-user \
  -e MYSQL_PASSWORD=smoke-test-password \
  -p 127.0.0.1::8080 \
  "${IMAGE}")

cleanup() {
  echo "----- container logs -----"
  docker logs "${CONTAINER_ID}" || true
  echo "---------------------------"
  docker rm -f "${CONTAINER_ID}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

PORT=$(docker port "${CONTAINER_ID}" 8080/tcp | head -n1 | sed 's/.*://')

echo "Waiting for the container to become ready..."
READY=""
for _ in $(seq 1 30); do
  if [ "$(docker inspect -f '{{.State.Running}}' "${CONTAINER_ID}" 2>/dev/null)" != "true" ]; then
    echo "ERROR: Container exited unexpectedly while waiting for readiness." >&2
    exit 1
  fi

  HEALTH=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "${CONTAINER_ID}" 2>/dev/null || true)
  if [ "${HEALTH}" = "healthy" ]; then
    READY="healthcheck"
    break
  fi
  if [ -z "${HEALTH}" ] && curl -fsS -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
    READY="http"
    break
  fi

  sleep 2
done

if [ -z "${READY}" ]; then
  echo "ERROR: Container did not become ready within the timeout (no healthy status and no HTTP response on :8080)." >&2
  exit 1
fi
echo "Container is ready (signal: ${READY})."

echo "Checking environment validation ran successfully..."
if ! docker logs "${CONTAINER_ID}" 2>&1 | grep -F "All required environment variables for Sendy are set" >/dev/null; then
  echo "ERROR: Expected environment validation success message not found in container logs." >&2
  exit 1
fi

echo "Validating the Sendy crontab with Supercronic..."
docker exec "${CONTAINER_ID}" /usr/local/bin/supercronic -test /etc/sendy.crontab

echo "Verifying S6 services are active..."
for service in apache2 php-fpm supercronic; do
  STATUS=$(docker exec "${CONTAINER_ID}" /command/s6-svstat "/run/service/${service}" 2>/dev/null || true)
  case "${STATUS}" in
    up\ *)
      echo "  ${service}: ${STATUS}"
      ;;
    *)
      echo "ERROR: S6 service '${service}' is not running (status: '${STATUS:-missing}')." >&2
      exit 1
      ;;
  esac
done

echo "Boot smoke test passed."
