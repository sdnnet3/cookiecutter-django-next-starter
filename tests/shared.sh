#!/bin/bash
set -euo pipefail
unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES COMPOSE_REMOVE_ORPHANS
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
id=trial$(openssl rand -hex 5)
export EDGE_NETWORK=$id HTTP_BIND=127.0.0.1:0 HTTPS_BIND=127.0.0.1:0
cd "$work"
cp -r "$root/edge" .
sites=("$work/${id}alpha" "$work/${id}beta")
prod() {
    docker compose -p "${dir##*/}-prod" --env-file "$dir/deploy/.env.production" -f "$dir/deploy/compose.yaml" -f "$dir/test.yaml" "$@"
}
edge() {
    docker compose -p "$id" -f edge/compose.yaml -f edge/test.yaml "$@"
}
cleanup() {
    if [[ -f edge/compose.yaml ]]; then edge down -v || true; fi
    for dir in "${sites[@]}"; do
        if [[ -f "$dir/test.yaml" ]]; then prod down -v --rmi local || true; fi
    done
    docker network rm "$id" || true
    rm -rf "$work"
}
trap cleanup EXIT
docker network create "$id"
for name in alpha beta; do
    dir=$work/$id$name
    domain=$name.test
    "$root/create.sh" --no-input project_name="$name" project_slug="$id$name" production_domain="$domain"
    python3 "$dir/scripts/init-env.py" --production
    cert=$work/certs/live/$domain
    mkdir -p "$cert"
    openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=$domain" -addext "subjectAltName=DNS:$domain,DNS:www.$domain" -keyout "$cert/privkey.pem" -out "$cert/fullchain.pem" 2>/dev/null
    cat > "$dir/test.yaml" <<YAML
services:
  web:
    volumes: ["$cert/fullchain.pem:/test.crt:ro"]
    environment:
      NODE_EXTRA_CA_CERTS: /test.crt
YAML
done
cat > edge/test.yaml <<YAML
services:
  nginx:
    volumes: ["$work/certs:/etc/letsencrypt:ro"]
    networks:
      default:
        aliases: [alpha.test, beta.test]
YAML
python3 edge/configure.py "${sites[0]}"
check_logs() {
    for container in "$@"; do
        settings=$(docker inspect -f '{{.HostConfig.LogConfig.Type}} {{index .HostConfig.LogConfig.Config "max-size"}} {{index .HostConfig.LogConfig.Config "max-file"}}' "$container")
        [[ $settings == "json-file 10m 3" ]]
    done
}
for dir in "${sites[@]}"; do
    prod build
    prod up -d --wait db
    prod run --rm backend python manage.py migrate
    prod run --rm backend python manage.py collectstatic --noinput
    prod up -d
    check_logs $(prod ps -q db backend web)
done
edge run --rm --no-deps nginx nginx -t
edge up -d
check_logs "$(edge ps -q nginx)"
edge port nginx 443
port=$(edge port nginx 443 | cut -d: -f2)
request() {
    curl --noproxy '*' -fsS --cacert "$work/certs/live/$domain/fullchain.pem" --resolve "$domain:$port:127.0.0.1" "https://$domain:$port$1"
}
check_hsts() {
    local host=$1 path=$2 status=$3 headers
    headers=$(curl --noproxy '*' -sS --cacert "$work/certs/live/$domain/fullchain.pem"         --resolve "$host:$port:127.0.0.1" -D - -o /dev/null "https://$host:$port$path" | tr -d '\r')
    grep -qE "^HTTP/[^ ]+ $status " <<< "$headers"
    [[ $(grep -ic '^strict-transport-security:' <<< "$headers") == 1 ]]
    grep -Fxiq 'Strict-Transport-Security: max-age=3600' <<< "$headers"
}
check() {
    domain=$1.test
    for attempt in {1..20}; do
        if request / > /dev/null 2>&1; then
            break
        fi
        sleep 1
    done
    request /api/health/ | grep -q '"ok"'
    request /admin/login/ | grep -q 'csrfmiddlewaretoken'
    request /static/admin/css/base.css > /dev/null
    page=$(request /)
    grep -q ">$1<" <<< "$page"
    grep -q 'Django and PostgreSQL connected' <<< "$page"
    check_hsts "$domain" / 200
    check_hsts "$domain" /api/health/ 200
    check_hsts "$domain" /static/admin/css/base.css 200
    check_hsts "$domain" /static/absent.css 404
    check_hsts "www.$domain" / 301
    echo "$domain passed"
}
check alpha
proxy=$(edge ps -q nginx)
export COMPOSE_FILE="$work/edge/compose.yaml:$work/edge/test.yaml" COMPOSE_PROJECT_NAME="$id"
python3 edge/configure.py --add --bootstrap "${id}beta" "${sites[1]}"
check alpha
python3 edge/configure.py --add "${sites[1]}"
check beta
check alpha
test "$proxy" = "$(edge ps -q nginx)"
dir=${sites[0]}
prod up -d --force-recreate --no-deps web
check beta
check alpha
