# Stage 1: Download and extract Sendy, install supercronic
FROM alpine:3.25.0 AS downloader
RUN apk add --no-cache curl unzip
WORKDIR /tmp

# Install supercronic for cron jobs (multi-architecture support)
ARG TARGETARCH
ENV SUPERCRONIC_VERSION=v0.2.51
RUN set -e && \
    if [ "$TARGETARCH" = "arm64" ]; then \
        SUPERCRONIC_URL="https://github.com/aptible/supercronic/releases/download/${SUPERCRONIC_VERSION}/supercronic-linux-arm64" && \
        SUPERCRONIC_SHA256SUM="4ae22576a78223d8ccdf5f3b3660a5cbb5288416bf0ca96afc4a36d195932b94"; \
    else \
        SUPERCRONIC_URL="https://github.com/aptible/supercronic/releases/download/${SUPERCRONIC_VERSION}/supercronic-linux-amd64" && \
        SUPERCRONIC_SHA256SUM="cc232108374e8e2b537045f2d5eaa1229f619db314c3ba6a14d38b35dc0aa123"; \
    fi && \
    curl -fsSLO "$SUPERCRONIC_URL" && \
    echo "${SUPERCRONIC_SHA256SUM}  $(basename "$SUPERCRONIC_URL")" | sha256sum -c - && \
    echo "Supercronic download verified."

# Expected Sendy version, asserted against the actual download below
ARG SENDY_VERSION

# Download and extract Sendy using a download link supplied as a build secret.
# The URL grants access to the commercial archive, so it must never be logged.
RUN --mount=type=secret,id=SENDY_ARCHIVE_URL \
    set -e && \
    report_download_failure() { \
        echo "--- sendy.co response headers (safe subset) ---" >&2; \
        grep -iE '^(content-type|content-length|content-disposition):' headers.txt >&2 || true; \
        echo "--- First 200 bytes of the downloaded body (non-printables shown as '.') ---" >&2; \
        head -c 200 sendy.zip 2>/dev/null | tr -c '[:print:]\n' '.' >&2 || true; \
        echo "" >&2; \
    } && \
    if [ -z "$SENDY_VERSION" ]; then \
        echo "ERROR: SENDY_VERSION build argument is required but was not provided." >&2 && \
        echo "Pass it with: docker build --build-arg SENDY_VERSION=<X.Y.Z>" >&2 && \
        exit 1; \
    fi && \
    if [ ! -s /run/secrets/SENDY_ARCHIVE_URL ]; then \
        echo "ERROR: SENDY_ARCHIVE_URL build secret is missing or empty." >&2 && \
        echo "Get a download link at https://sendy.co/get-updated and pass it as that secret." >&2 && \
        exit 1; \
    fi && \
    echo "Downloading Sendy (expecting version ${SENDY_VERSION})..." && \
    if ! curl -fsSL --retry 3 --retry-all-errors --retry-delay 5 -D headers.txt -o sendy.zip "$(cat /run/secrets/SENDY_ARCHIVE_URL)"; then \
        echo "ERROR: Failed to download Sendy. Please verify:" >&2 && \
        echo "  - The SENDY_ARCHIVE_URL secret holds a current download link" >&2 && \
        echo "  - The link has not expired (Sendy download links are valid for 7 days)" >&2 && \
        echo "  - Network connectivity to the download host" >&2 && \
        exit 1; \
    fi && \
    echo "Validating download..." && \
    RESPONSE_TYPE=$(grep -i '^content-type:' headers.txt | tail -n1 | sed 's/^[^:]*:[[:space:]]*//; s/\r$//') && \
    if [ "$RESPONSE_TYPE" != "application/zip" ]; then \
        echo "ERROR: The download responded with 'Content-Type: ${RESPONSE_TYPE}', not application/zip." >&2 && \
        echo "This usually means the download link expired or was already used, or the host served" >&2 && \
        echo "an error or challenge page instead of the archive." >&2 && \
        report_download_failure && \
        exit 1; \
    fi && \
    if ! unzip -t sendy.zip >/dev/null 2>&1; then \
        echo "ERROR: Downloaded file is not a valid ZIP archive." >&2 && \
        echo "This usually means the download link expired or the file" >&2 && \
        echo "was truncated or replaced by an error page." >&2 && \
        report_download_failure && \
        exit 1; \
    fi && \
    echo "Verifying downloaded version..." && \
    ACTUAL_VERSION=$(grep -i 'content-disposition' headers.txt | grep -oiE 'sendy-[0-9]+(\.[0-9]+)+' | grep -oE '[0-9]+(\.[0-9]+)+' | head -n1) && \
    if [ -n "$ACTUAL_VERSION" ] && [ "$ACTUAL_VERSION" != "$SENDY_VERSION" ]; then \
        echo "ERROR: Version mismatch. Requested '${SENDY_VERSION}' but the archive served is '${ACTUAL_VERSION}'." >&2 && \
        echo "Request a download link for the intended version at https://sendy.co/get-updated." >&2 && \
        exit 1; \
    fi && \
    if [ -z "$ACTUAL_VERSION" ]; then \
        echo "Skipping version cross-check: the download response carried no filename in Content-Disposition." >&2; \
    else \
        echo "Verified: downloaded version ${ACTUAL_VERSION} matches requested version."; \
    fi && \
    echo "Extracting Sendy..." && \
    unzip -q sendy.zip && \
    if [ ! -d "sendy" ]; then \
        echo "ERROR: Sendy directory not found after extraction." >&2 && \
        echo "The downloaded ZIP file may be corrupted or invalid." >&2 && \
        exit 1; \
    fi && \
    rm sendy.zip headers.txt && \
    echo "Sendy download complete (version ${ACTUAL_VERSION})."

# Stage 2: Final image
FROM serversideup/php:8.5-fpm-apache-v5.2.2

USER root

# Enable Apache mod_rewrite module
RUN a2enmod rewrite

# Install gettext/calendar PHP extensions
RUN install-php-extensions gettext calendar

# Copy supercronic binary from downloader stage and make it executable
COPY --from=downloader /tmp/supercronic-linux-* /usr/local/bin/supercronic
RUN chmod +x /usr/local/bin/supercronic

# Copy crontab file
COPY --chown=www-data:www-data sendy.crontab /etc/sendy.crontab

# Copy Sendy files from downloader stage
COPY --from=downloader --chown=www-data:www-data /tmp/sendy /var/www/html

# Copy our environment-aware config (overwrites vendor config.php)
COPY --chown=www-data:www-data includes/config.php /var/www/html/includes/config.php

# Copy custom entrypoint scripts
COPY --chmod=755 entrypoint.d/ /etc/entrypoint.d/

# Copy custom S6 services
COPY --chmod=755 s6-rc.d/ /etc/s6-overlay/s6-rc.d/

# Add custom S6 services to the user bundle (S6 Overlay v3.2.3+ location)
COPY --chmod=755 user-bundles.d/ /etc/s6-overlay/user-bundles.d/

# Sendy environment variables
ENV APACHE_DOCUMENT_ROOT="/var/www/html"
ENV PHP_OPCACHE_ENABLE=1

# OCI metadata. These labels override the base image values so the published
# image points at this repository instead of serversideup/docker-php.
ARG SENDY_VERSION
ARG BUILD_REVISION=unknown
ARG BUILD_CREATED=unknown
LABEL org.opencontainers.image.title="Sendy" \
      org.opencontainers.image.description="Self-hosted Sendy email newsletter app on PHP 8.5 with Apache, health checks and Cloudflare support" \
      org.opencontainers.image.url="https://github.com/marcelorodrigo/sendy" \
      org.opencontainers.image.source="https://github.com/marcelorodrigo/sendy" \
      org.opencontainers.image.documentation="https://github.com/marcelorodrigo/sendy/blob/master/README.md" \
      org.opencontainers.image.vendor="Marcelo Rodrigo" \
      org.opencontainers.image.authors="Marcelo Rodrigo" \
      org.opencontainers.image.version="${SENDY_VERSION}" \
      org.opencontainers.image.revision="${BUILD_REVISION}" \
      org.opencontainers.image.created="${BUILD_CREATED}" \
      org.opencontainers.image.licenses="MIT AND LicenseRef-Sendy-Commercial" \
      org.opencontainers.image.base.name="docker.io/serversideup/php:8.5-fpm-apache-v5.2.2"

# Switch to www-data user for runtime
USER www-data
VOLUME ["/var/www/html/uploads", "/var/www/html/locale"]
