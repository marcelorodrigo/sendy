# Fresh install

Sendy is installed by visiting it in a browser, not by a command. The container starts, serves
Sendy's own installer, and you complete the setup there.

## Before you start

- [ ] A valid Sendy license.
- [ ] `SENDY_URL` set to the exact URL the license is registered to, including the scheme. A
      mismatched domain is the most common reason the installer refuses to run.
- [ ] A MySQL-compatible database with an empty database (or no tables) and a user that may
      create tables in it. A database that already contains Sendy tables is not a fresh install —
      see [Existing database](existing-database.md).
- [ ] A volume mounted at `/var/www/html/uploads`, or your logo and attachments are lost on the
      next container replacement.

If you need a database too, the [compose example with a database](../examples/compose-with-database.yml)
creates both.

## Install

1. Create `compose.yml` from the example, then replace `SENDY_URL`, the passwords, and the
   database name if you want a different one.

2. Start it:

   ```bash
   docker compose up -d
   docker compose logs -f sendy
   ```

   Wait for the log line `✅ All required environment variables for Sendy are set` and for the
   container to report `healthy`.

3. Open `SENDY_URL` in a browser. The root redirects to `/_install.php`, Sendy's installer.

4. Click **Install now** and create the admin account.

5. Log in and continue in Sendy itself: Amazon SES credentials, the sending domain, your first
   list. Those steps are Sendy's documentation, not this image's.

## After the install

- Keep the `uploads` volume: it holds brand assets, logos, CSV files and attachments.
- Background jobs (scheduled campaigns, autoresponders, CSV imports) already run inside the
  container; nothing to configure. See [Background jobs](background-jobs.md).
- If Sendy is served over HTTPS from a reverse proxy, set `SENDY_URL` to the `https://` URL, so
  links in sent mail and redirects do not point at the wrong host. See
  [Reverse proxy](reverse-proxy.md).
- Add a backup routine now rather than after the first campaign. See [Backups](backups.md).

## If the installer refuses to run

| Message | Cause |
|---------|-------|
| `Invalid license or domain` | `SENDY_URL` does not match the domain registered to your license, or the license needs an upgrade for this Sendy version. |
| The installer redirects straight back to the home page | The database already has Sendy tables. Point the container at the right database instead of reinstalling. |
| `Use a new database instead` | The database contains some Sendy tables but not all of them, usually from an interrupted install. Use an empty database. |
| Connection error during install | The container cannot reach the database. See [Troubleshooting](troubleshooting.md#database-connection-failures). |

More in [Troubleshooting](troubleshooting.md).
