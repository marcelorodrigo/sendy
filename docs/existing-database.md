# Existing database

Use this when your Sendy database already exists: it came from a previous container, another
server, a managed database service, or a dump you restored yourself. The container connects to
it; it never creates, migrates or deletes tables on its own.

## What the database needs

- MySQL or MariaDB, reachable from the container over TCP.
- Database tables owned by the application user: Sendy creates and alters tables during its
  install and during Sendy's own updates, so the user needs `CREATE`, `ALTER`, `INDEX`, `INSERT`,
  `UPDATE`, `DELETE` and `SELECT` on the database.
- A charset that matches the data. `utf8mb4` is the default and the right choice unless you
  deliberately use another one.

Only these connection settings are forwarded to Sendy: host, port, user, password, database and
charset. TLS options, Unix sockets and failover host lists are not exposed; a managed database
that refuses plaintext connections cannot be used through this image as-is.

## Point the container at it

Use [the existing-database example](../examples/compose-existing-db.yml), or:

```bash
docker volume create sendy_uploads

docker run -d --name sendy \
  -e SENDY_URL=https://newsletters.example.com \
  -e MYSQL_HOST=db.example.com \
  -e MYSQL_PORT=3306 \
  -e MYSQL_USER=sendy \
  -e MYSQL_PASSWORD=change-me \
  -e MYSQL_DATABASE=sendy \
  -e MYSQL_CHARSET=utf8mb4 \
  -v sendy_uploads:/var/www/html/uploads \
  -p 8080:8080 \
  marcelorodrigo/sendy:latest
```

Then open `SENDY_URL`. Because the tables already exist, Sendy skips the installer and shows the
login page. If you use an SQL dump instead of a live database, restore it first, then start the
container.

## Grant the user a database

If the database is empty and you need to create the user yourself:

```sql
CREATE DATABASE sendy CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'sendy'@'%' IDENTIFIED BY 'change-me';
GRANT ALL PRIVILEGES ON sendy.* TO 'sendy'@'%';
FLUSH PRIVILEGES;
```

`ALL PRIVILEGES` on one database is enough and simpler than listing individual grants.

## Reach the database from inside the container

- **Another container in the same Compose project:** use its service name as `MYSQL_HOST` and
  attach both services to the same network. `depends_on` only orders startup; it does not make the
  database wait until it accepts connections, so a first start may log a connection error for a
  few seconds. The container keeps running and the next page load reconnects.
- **A database on the Docker host:** `MYSQL_HOST=host.docker.internal` on Docker Desktop. On Linux
  use the bridge gateway (`--add-host=host.docker.internal:host-gateway`) or the host's private
  IP, and make sure MySQL listens on more than `127.0.0.1`.
- **A database on another machine:** `MYSQL_HOST` is the DNS name or IP, `MYSQL_PORT` the port.
  Open that port in the firewall for the Docker host.

Verify connectivity from the container before blaming Sendy:

```bash
docker compose exec sendy sh -c 'php -r "var_dump(@fsockopen(getenv(\"MYSQL_HOST\"), (int)(getenv(\"MYSQL_PORT\") ?: 3306), \$e, \$s, 5));"'
```

`true` means the network path works; a connection error means firewall, host or port.

## Should the database live in Docker?

Both are fine. A database container with a named volume (as in
[the example with a database](../examples/compose-with-database.yml)) keeps everything in one
Compose project and is the easiest to back up as a pair. An external database is easier to
operate, monitor and scale, and lets you replace the Sendy container without touching data.

Either way, see [Backups](backups.md) — the database and the `uploads` volume belong together.

## Next

- Moving from a non-Docker installation: [Migrating to Docker](migrating-from-self-hosted.md).
- Upgrading a database-backed installation: [Upgrading](upgrading.md).
- Connection errors: [Troubleshooting](troubleshooting.md#database-connection-failures).
