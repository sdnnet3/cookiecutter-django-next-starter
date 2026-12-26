#!/usr/bin/env bash
# Offline SSH, DNS and ACME fixtures. Run the real project, Docker and Nginx.
set -euo pipefail
unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES COMPOSE_REMOVE_ORPHANS
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
id=trial$(openssl rand -hex 5)
export HOME="$work/home" EDGE_NETWORK=$id
export slug=${id}beta domain=beta.example.com
export edge="$HOME/edge" certs="$work/certs"
mkdir -p "$edge" "$work/bin" "$certs/live/$domain"
cd "$work"
cp "$root"/edge/{configure.py,add_site.py,common.conf} "$edge"
proxy() { (cd "$edge" && docker compose -p "$id" "$@"); }
cleanup() {
  if [[ -f "$edge/compose.yaml" ]]; then proxy down -v || true; fi
  project=$HOME/sites/$slug
  if [[ -f "$project/deploy/.env.production" ]]; then
    docker compose -p "$slug-prod" --env-file "$project/deploy/.env.production" -f "$project/deploy/compose.yaml" down -v --rmi local || true
  fi
  for service in web backend; do
    docker images --format '{{.Repository}}:{{.Tag}}' --filter "reference=$slug-prod-$service:*" | xargs -r docker image rm || true
  done
  docker network rm "$id" || true
  rm -rf "$work"
}
trap cleanup EXIT
docker network create "$id"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=$domain" -addext "subjectAltName=DNS:$domain,DNS:www.$domain" -keyout "$certs/live/$domain/privkey.pem" -out "$certs/live/$domain/fullchain.pem" 2>/dev/null
cat > "$edge/compose.yaml" <<YAML
name: $id
services:
  nginx:
    image: nginx:stable-alpine
    ports: ["127.0.0.1:0:80", "127.0.0.1:0:443"]
    networks:
      default:
        aliases: [$domain]
    volumes:
      - ./common.conf:/etc/nginx/conf.d/default.conf:ro
      - ./existing.conf:/etc/nginx/conf.d/existing.conf:ro
      - $certs:/etc/letsencrypt:ro
  certbot:
    image: nginx:stable-alpine
    entrypoint: ["/bin/true"]
    profiles: [certs]
networks:
  default:
    external: true
    name: $id
YAML
echo 'server { listen 80; server_name primary.example.com; return 200 "existing-site"; }' > "$edge/existing.conf"
proxy up -d nginx
http=$(proxy port nginx 80 | cut -d: -f2)
https=$(proxy port nginx 443 | cut -d: -f2)
export http https
before=$(proxy ps -q nginx)
cat > "$edge/check.sh" <<'SH'
#!/bin/bash
curl -fsS -H 'Host: primary.example.com' "http://127.0.0.1:$http/" | grep -Fx existing-site
SH
cat > bin/getent <<'SH'
#!/bin/bash
echo '192.0.2.10 STREAM'
SH
cat > bin/ssh <<'SH'
#!/bin/bash
set -eu
command=${!#}
[[ " $* " == *" operator@192.0.2.10 "* && " $* " == *" -i $HOME/.ssh/id_ed25519 "* ]]
if [[ $command == "bash -s -- $slug $domain primary primary.example.com" ]]; then
  project="$HOME/sites/$slug"
  test ! -e "$project/.env"
  test ! -e "$project/server.conf"
  test ! -e "$project/deploy/.env.production"
  sed -i "/^  web:$/a\    volumes: [\"$certs/live/$domain/fullchain.pem:/test.crt:ro\"]" "$project/deploy/compose.yaml"
  sed -i "/DJANGO_URL:/a\      NODE_EXTRA_CA_CERTS: /test.crt" "$project/deploy/compose.yaml"
fi
exec bash -c "$command"
SH
cat > bin/curl <<'SH'
#!/bin/bash
exec /usr/bin/curl --noproxy '*' --cacert "$certs/live/$domain/fullchain.pem" --connect-to "$domain:443:127.0.0.1:$https" --connect-to "www.$domain:443:127.0.0.1:$https" "$@"
SH
chmod +x "$edge/check.sh" bin/*
export PATH="$work/bin:$PATH"
"$root/new-site.sh" local_only local.example.com 'Local only'
test ! -e "$HOME/sites"
config="$HOME/.config/cookiecutter-django-next-starter/server.conf"
mkdir -p "$HOME/.ssh" "$(dirname "$config")"
touch "$HOME/.ssh/id_ed25519"
if "$root/new-site.sh" --deploy "$slug" "$domain" Beta </dev/null > "$work/config-check.log" 2>&1; then
  exit 1
elif grep -q 'owner-only' "$work/config-check.log"; then
  echo 'Missing configuration rejected'
else
  exit 1
fi
cp "$root/edge/server.conf.example" "$config"
chmod 644 "$config"
if "$root/release-site.sh" --rollback "$slug" </dev/null > "$work/config-check.log" 2>&1; then
  exit 1
elif grep -q 'owner-only' "$work/config-check.log"; then
  echo 'Insecure configuration rejected'
else
  exit 1
fi
chmod 600 "$config"
if "$root/new-site.sh" --deploy primary other.example.com 'Reserved' ||
   "$root/new-site.sh" --deploy beta primary.example.com 'Reserved' ||
   "$root/new-site.sh" --deploy beta www.primary.example.com 'Reserved'; then
  echo "Reserved project or hostname accepted" >&2
  exit 1
fi
printf 'cancel\n' | "$root/new-site.sh" --deploy "$slug" "$domain" Beta
test ! -e "$HOME/sites"
printf '%s\n' "$domain" | "$root/new-site.sh" --deploy "$slug" "$domain" Beta
test "$before" = "$(proxy ps -q nginx)"
test "$(stat -c %a "$HOME/sites/$slug/deploy/.env.production")" = 600
test "$(stat -c %a "$slug/.env")" = 600
! cmp -s "$slug/.env" "$HOME/sites/$slug/deploy/.env.production"
"$edge/check.sh"
echo 'Launch passed'
if [[ ${1:-} == --releases ]]; then
  source "$root/tests/releases.sh"
fi
