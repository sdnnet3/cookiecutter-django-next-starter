#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
umask 077
mkdir -p backups
tmp=$(mktemp backups/.snapshot-XXXXXXXX)
trap 'rm -f "$tmp"' EXIT
docker compose exec -T db pg_dump -U postgres -Fc app_db > "$tmp"
docker compose exec -T db pg_restore --file=/dev/null < "$tmp"
file="backups/{{ cookiecutter.project_slug }}-$(date -u +%Y%m%dT%H%M%SZ)-${tmp##*-}.dump"
mv "$tmp" "$file"
echo "Checked $file"
