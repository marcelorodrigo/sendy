#!/usr/bin/env bash
#
# Documentation checks, run locally and in CI.
#   1. every relative link in the documentation resolves
#   2. every environment variable read by includes/config.php is documented
#   3. the example Compose files are valid
#
# Usage: bash .github/scripts/check-docs.sh
set -euo pipefail

cd "$(dirname "$0")/../.."

# The README duplicates the configuration table on purpose; the variable check keeps it honest.
errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT

fail() {
  echo "::error::$*" >&2
  echo "  $*" >>"$errors"
}

echo "==> Checking relative links"
link_count=0
while IFS= read -r file; do
  dir="$(dirname "$file")"
  links="$(grep -oE '\]\([^)[:space:]]+\)' "$file" | sed -E 's/^\]\((.*)\)$/\1/' || true)"
  [ -n "$links" ] || continue

  while IFS= read -r target; do
    [ -n "$target" ] || continue
    case "$target" in
      http://* | https://* | mailto:* | '#'*) continue ;;
    esac

    path="${target%%#*}"
    anchor=""
    case "$target" in
      *'#'*) anchor="${target#*#}" ;;
    esac

    if [ -n "$path" ]; then
      link_count=$((link_count + 1))
      if [ ! -e "$dir/$path" ]; then
        fail "$file: broken link to '$target'"
        continue
      fi
      resolved="$dir/$path"
    else
      resolved="$file"
    fi

    if [ -n "$anchor" ] && [ -f "$resolved" ]; then
      case "$resolved" in
        *.md) ;;
        *) continue ;;
      esac
      slugs="$(grep -E '^#+ ' "$resolved" \
        | sed -E 's/^#+ //; s/[`*]//g' \
        | tr '[:upper:]' '[:lower:]' \
        | sed -E 's/[^a-z0-9 _-]//g; s/ +/-/g; s/^-//; s/-$//')"
      if ! grep -qxF "$anchor" <<<"$slugs"; then
        fail "$file: link to '$target' has no matching heading in '$resolved'"
      fi
    fi
  done <<<"$links"
done < <(git ls-files --cached --others --exclude-standard '*.md')

echo "    checked ${link_count} relative links"

echo "==> Checking that every config.php environment variable is documented"
documented_files="docs/reference.md README.md"
variables="$(grep -oE "getenv\('[A-Za-z0-9_]+'\)" includes/config.php \
  | sed -E "s/getenv\('([^']+)'\)/\1/" \
  | sort -u)"
while IFS= read -r var; do
  [ -n "$var" ] || continue
  for documented in $documented_files; do
    if ! grep -q "\`${var}\`" "$documented"; then
      fail "${documented}: environment variable '${var}' is missing"
    fi
  done
done <<<"$variables"
echo "    checked $(printf '%s\n' "$variables" | grep -c .) variables in ${documented_files}"

echo "==> Validating example Compose files"
for example in examples/*.yml; do
  docker compose -f "$example" config --quiet ||
    fail "$example: docker compose config failed"
done

if [ -s "$errors" ]; then
  echo "Documentation checks failed:" >&2
  sed 's/^/  - /' "$errors" >&2
  exit 1
fi

echo "All documentation checks passed."
