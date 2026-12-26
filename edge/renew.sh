#!/bin/sh
set -eu
cd "$(dirname "$0")"
docker compose run --rm -T certbot renew --quiet
docker compose exec -T nginx nginx -t
docker compose exec -T nginx nginx -s reload
