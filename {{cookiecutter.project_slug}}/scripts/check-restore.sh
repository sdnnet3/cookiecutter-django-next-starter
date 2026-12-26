#!/bin/sh
set -eu
file=${1:?Provide the path of a trusted local PostgreSQL dump}
test -s "$file"
# Isolate the restore from the running application and its database.
id=$(docker run -d --rm --network none --tmpfs /var/lib/postgresql/data \
  -e POSTGRES_PASSWORD="$(python3 -c 'import secrets;print(secrets.token_hex(32))')" \
  -e POSTGRES_USER=app_db postgres:17-bookworm)
trap 'docker stop "$id" >/dev/null' EXIT
tries=0
until docker exec "$id" pg_isready -h 127.0.0.1 -U app_db >/dev/null; do
    tries=$((tries + 1))
    [ "$tries" -lt 60 ] || exit 1
    sleep 1
done
docker exec -i "$id" pg_restore --exit-on-error -U app_db -d app_db < "$file"
docker exec "$id" psql -U app_db -d app_db -v ON_ERROR_STOP=1 \
    -c 'SELECT count(*) AS users FROM auth_user;' \
    -c 'SELECT count(*) AS sessions FROM django_session;'
