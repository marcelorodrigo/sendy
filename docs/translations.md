# Translations

Sendy ships English (`en_US`) translations in `/var/www/html/locale`. To use another language, or
to change the English text, mount your own `locale` volume.

## Structure

```
/var/www/html/locale/
└── en_US/
    └── LC_MESSAGES/
        ├── default.po   # human-readable translation source
        └── default.mo   # compiled translation Sendy reads
```

Both files must be present. Sendy loads the `.mo` file; the `.po` file is what you edit and compile.

## Get the defaults as a starting point

```bash
docker compose exec sendy tar cf - -C /var/www/html/locale . | tar xf - -C ./locale
```

Edit `./locale`, then mount it:

```yaml
services:
  sendy:
    volumes:
      - sendy_uploads:/var/www/html/uploads
      - ./locale:/var/www/html/locale
```

Restart the container and reload Sendy.

The mount replaces the directory completely, so include every language you need — an empty or
partial directory leaves Sendy without translations.

## Use a volume instead of a directory

If you do not want to keep translations next to `compose.yml`, load them into a named volume. The
container runs as user and group `33`, and it does not fix ownership of mounted directories at
runtime, so set it while loading:

```bash
docker volume create sendy_locale
docker run --rm \
  -v sendy_locale:/data \
  -v "$PWD/locale:/src:ro" \
  alpine sh -c 'cp -a /src/. /data/ && chown -R 33:33 /data'
```

```yaml
    volumes:
      - sendy_locale:/var/www/html/locale
```

With a host directory, `sudo chown -R 33:33 ./locale` achieves the same. Without it the files are
readable but Sendy cannot compile or replace them, and PHP logs permission errors.

## Add a language

```bash
mkdir -p ./locale/pt_BR/LC_MESSAGES
cp ./locale/en_US/LC_MESSAGES/default.po ./locale/pt_BR/LC_MESSAGES/default.po
# translate, then compile:
msgfmt -o ./locale/pt_BR/LC_MESSAGES/default.mo ./locale/pt_BR/LC_MESSAGES/default.po
```

Restart the container afterwards.

## Change existing English text

Edit `./locale/en_US/LC_MESSAGES/default.po`, compile it to `default.mo`, restart. Keep the `msgid`
strings untouched: they are the keys Sendy looks up. Only change `msgstr`.

## Verify

```bash
docker compose restart sendy
docker compose logs --tail 50 sendy      # look for PHP warnings about locale or permissions
docker compose exec sendy ls -ln /var/www/html/locale
```

Reload Sendy in the browser and check a page whose text you changed.

## Troubleshooting

| Symptom | Cause |
|---------|-------|
| Nothing changed | Only `.po` was updated; the `.mo` is what Sendy reads. Recompile. |
| Some strings fall back to English | Those `msgid` entries are missing from your `.po`, or the `.mo` is stale. |
| `Permission denied` in the logs | The mounted directory is not writable by uid `33`. |
| Pages break after mounting | The mounted directory is empty or lacks `default.mo`. |

## Further reading

- [GNU gettext manual](https://www.gnu.org/software/gettext/manual/gettext.html)
- [Poedit](https://poedit.net/), a translation editor that compiles `.mo` files
- [Sendy documentation](https://sendy.co/get-started?ref=AQhuL)
