# Background jobs

Sendy needs three scheduled jobs: sending scheduled campaigns, processing autoresponders, and
importing CSV files. The image runs them for you with [supercronic](https://github.com/aptible/supercronic);
there is no cron daemon to install and nothing in your Compose file to add.

## What runs

| Job | Schedule | Endpoint |
|-----|----------|----------|
| Scheduled campaigns | every 5 minutes | `/scheduled.php` |
| Autoresponders | every minute | `/autoresponders.php` |
| CSV imports | every minute | `/import-csv.php` |

The schedule lives in `/etc/sendy.crontab`; the jobs are plain `curl` calls against
`http://localhost:8080`, so they exercise the same application the browser does.

Both services are supervised by s6 inside the container. If supercronic exits, s6 restarts it, and
the container logs show why.

## Check that it runs

```bash
# the service is up
docker compose exec sendy /command/s6-svstat /run/service/supercronic

# the crontab is valid
docker compose exec sendy /usr/local/bin/supercronic -test /etc/sendy.crontab

# recent job output
docker compose logs sendy | grep -i -E 'scheduled|autoresponder|import-csv'
```

Supercronic logs the start of every job and any non-zero exit, so a campaign that never leaves
"draft" while its send time has passed is usually visible here.

## Time zones

Schedules are evaluated in the container's time zone, which is UTC unless you set `TZ`:

```yaml
    environment:
      TZ: "Europe/Amsterdam"
```

Sendy's own campaign scheduling is handled by the application and its stored times, not by the
container's time zone, but log timestamps and the cron schedule follow `TZ`.

## Disabling a job

Rebuild the image with your own `sendy.crontab`, or mount one over it:

```yaml
    volumes:
      - ./sendy.crontab:/etc/sendy.crontab:ro
```

A mounted crontab must stay valid for supercronic, or the service refuses to start and the
container logs say so.

## Why supercronic

A cron daemon expects to be PID 1 and needs a writable `/etc/cron.d`; neither holds in a container.
Supercronic runs in the foreground as a supervised process, logs job output to stdout, and supports
time zones and multiple architectures. That keeps the container a single-application image with one
log stream.

## Related

- Campaigns that stay `draft` or subscribers that never receive a confirmation:
  [Troubleshooting](troubleshooting.md).
- Sendy's own scheduling documentation: [sendy.co](https://sendy.co/get-started?ref=AQhuL).
