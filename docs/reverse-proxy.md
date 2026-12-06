# Reverse proxy, HTTPS and Cloudflare

The container listens on **`8080` for HTTP** and **`8443` for HTTPS**, both as an unprivileged
user, so neither can bind ports 80 or 443 itself. Two things follow:

- To serve the standard ports, something in front of the container maps `80`/`443` to it.
- That something is normally a reverse proxy, which is also where TLS ends.

By default the container serves **plain HTTP on both ports**: HTTPS is only enabled when
`SSL_MODE` is set. Publishing `443:8443` without setting `SSL_MODE` gives you plaintext HTTP on
the HTTPS port.

## Pick your setup

| Your setup | Publish | `TRUSTED_PROXY` |
|------------|---------|-----------------|
| No proxy, container reachable directly (port `8080`) | `8080:8080` | `off` |
| Traefik, Caddy or nginx in front | `8080:8080` to the proxy, nothing published publicly | `local` |
| Traefik, Caddy or nginx in front, and Cloudflare in front of that | as above | `cloudflare` |
| Sucuri in front | as above | `sucuri` |
| TLS terminated by the container itself | `8080:8080` and `443:8443` | as above, depending on what is in front |

## `TRUSTED_PROXY`

Behind a proxy, Apache sees the proxy's IP address instead of the visitor's, and Sendy stores that
address with every subscriber and in campaign statistics. `TRUSTED_PROXY` tells the web server
which proxies to trust and which header holds the real client address. It is provided by the base
image, so any value the base image accepts works here.

| Value | Use when | Reads the client IP from |
|-------|----------|--------------------------|
| `cloudflare` (default) | Traffic comes through Cloudflare | `CF-Connecting-IP` |
| `sucuri` | Traffic comes through Sucuri | `X-Forwarded-For` |
| `local` | Your own proxy is the only thing in front, including proxies in Docker | `X-Forwarded-For` |
| `off` | The container is reached directly | nothing; the connecting address is used |

`cloudflare` trusts Cloudflare's ranges and private networks, but it reads `CF-Connecting-IP`, a
header plain Traefik or Caddy does not set. Behind your own proxy that leaves Sendy recording the
proxy's address, which is why `local` is the value to remember. If Cloudflare is in front of your
proxy, `cloudflare` works and covers both hops.

Also set `SENDY_URL` to the public URL, including the scheme the visitor uses. It is stored in the
database and used to build links in mail and for redirects; an `http://` value behind an HTTPS
proxy sends subscribers to `http://` URLs that redirect, or break.

## A complete example: Caddy

Caddy obtains and renews certificates itself, so it is the shortest correct setup. The full file is
[`examples/compose-caddy.yml`](../examples/compose-caddy.yml); replace the domain and the passwords
and start it with `docker compose up -d`.

The parts that matter are the two services:

```yaml
services:
  sendy:
    environment:
      SENDY_URL: "https://newsletters.example.com"
      MYSQL_HOST: "mysql"
      MYSQL_USER: "sendy"
      MYSQL_PASSWORD: "change-me"
      MYSQL_DATABASE: "sendy"
      TRUSTED_PROXY: "local"
    depends_on:
      - mysql

  caddy:
    image: caddy:2
    ports:
      - "80:80"
      - "443:443"
    command: caddy reverse-proxy --from newsletters.example.com --to sendy:8080
    volumes:
      - caddy_data:/data
    depends_on:
      - sendy
```

Only Caddy publishes ports. `sendy` is reachable on the Compose network as `sendy:8080`, and the
container's own port is not exposed to the internet — the proxy is not optional, which is what
makes a trusted-proxy setting safe.

The container is reached over HTTP, so leave `SSL_MODE` unset.

## Traefik

Labels instead of a published port. The same service definition as above applies:

```yaml
services:
  sendy:
    image: marcelorodrigo/sendy:latest
    environment:
      SENDY_URL: "https://newsletters.example.com"
      TRUSTED_PROXY: "local"
    labels:
      - "traefik.enable=true"
      - "traefik.http.routers.sendy.rule=Host(`newsletters.example.com`)"
      - "traefik.http.routers.sendy.entrypoints=websecure"
      - "traefik.http.routers.sendy.tls.certresolver=letsencrypt"
      - "traefik.http.services.sendy.loadbalancer.server.port=8080"
    networks:
      - proxy
```

See [the Traefik example](../examples/compose-traefik.yml) for the full file, including the
Traefik service and its Let's Encrypt resolver.

## nginx

```nginx
server {
    listen 443 ssl;
    server_name newsletters.example.com;

    ssl_certificate     /etc/letsencrypt/live/newsletters.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/newsletters.example.com/privkey.pem;

    client_max_body_size 64m;

    location / {
        proxy_pass         http://127.0.0.1:8080;
        proxy_set_header   Host              $host;
        proxy_set_header   X-Real-IP         $remote_addr;
        proxy_set_header   X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header   X-Forwarded-Proto $scheme;
    }
}

server {
    listen 80;
    server_name newsletters.example.com;
    return 301 https://$host$request_uri;
}
```

Keep `client_max_body_size` generous: CSV subscriber imports and attachments go through the same
endpoint. The container's port must be published to `127.0.0.1` only
(`-p 127.0.0.1:8080:8080`), otherwise visitors can bypass the proxy.

## Terminating HTTPS inside the container

The base image (`serversideup/php`) can end TLS itself. Use this only when you cannot run a proxy
in front — there is no automatic renewal with it, and replacing the container replaces
self-signed certificates.

| `SSL_MODE` | Port 8080 | Port 8443 |
|------------|-----------|-----------|
| `off` (default) | HTTP | not used |
| `mixed` | HTTP | HTTPS |
| `full` | redirects to HTTPS | HTTPS |

```yaml
services:
  sendy:
    image: marcelorodrigo/sendy:latest
    ports:
      - "80:8080"
      - "443:8443"
    environment:
      SENDY_URL: "https://newsletters.example.com"
      SSL_MODE: "full"
      # SSL_CERTIFICATE_FILE: "/etc/ssl/custom/example.com.crt"
      # SSL_PRIVATE_KEY_FILE: "/etc/ssl/custom/example.com.key"
    volumes:
      - sendy_uploads:/var/www/html/uploads
      - ./certs:/etc/ssl/custom:ro
```

Without the two certificate variables the container generates a self-signed certificate, which
browsers reject. With your own files, mount them read-only and make sure `www-data` (uid `33`) can
read the key:

```bash
sudo chown 33:33 ./certs/example.com.key && chmod 600 ./certs/example.com.key
```

The certificate file must be the full chain, PEM encoded. Renewal is yours: replace the file and
restart the container.

Alternatively, keep `SSL_MODE` at `off` and terminate TLS in your proxy, which is the recommended
default in these docs and in the base image's own documentation.

## Common mistakes

| Symptom | Cause |
|---------|-------|
| `https://` shows a handshake error or plain text | `443:8443` was published without `SSL_MODE`; the container speaks HTTP on 8443. |
| Redirect loop after login | `SENDY_URL` does not match the URL visitors use, usually `http://` behind an HTTPS proxy, or a trailing slash. |
| Sendy records the proxy's IP for subscribers | `TRUSTED_PROXY` is still `cloudflare` behind your own proxy; set `local`. |
| Cloudflare in front, still the proxy's IP | Cloudflare IP ranges changed, or traffic does not come from Cloudflare. Pull a newer image. |
| Links in campaigns point at the wrong host | `SENDY_URL` was changed after the install; use the URL the install was performed on, or update it in Sendy's settings. |
| `413 Request Entity Too Large` on import | `client_max_body_size` in nginx is too small. |

Also verify the proxy chain: if the container's port is reachable directly, a client can forge the
forwarding headers and Sendy stores whatever it sent. Publish `8080` only to the proxy, or firewall
it.
