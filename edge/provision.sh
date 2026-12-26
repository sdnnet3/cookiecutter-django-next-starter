#!/usr/bin/env bash
set -euo pipefail
umask 077
# Parse the complete script before Docker can consume the SSH input stream.
main() {
  slug=$1
  domain=$2
  protected_slug=$3
  protected_domain=$4
  [[ $slug =~ ^[a-z][a-z0-9_-]{0,49}$ && $slug != "$protected_slug" ]]
  [[ $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]]
  [[ -n $protected_slug && -n $protected_domain ]]
  [[ $domain != "$protected_domain" && $domain != *."$protected_domain" ]]
  sites=$HOME/sites
  project=$sites/$slug
  edge=$HOME/edge
  [[ ! -L $sites && ! -L $project && -d $project ]]
  unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES COMPOSE_REMOVE_ORPHANS
  exec 9>"$sites/.provision.lock"
  flock -n 9 || { echo "A site is already being provisioned." >&2; exit 1; }
  cd "$project"
  [[ $(head -1 deploy/compose.yaml) == "name: $slug-prod" ]]
  grep -Fxq "    server_name $domain www.$domain;" deploy/bootstrap.conf
  grep -Fxq "    server_name $domain www.$domain;" deploy/site.conf
  [[ ! -e deploy/.env.production && ! -e $edge/sites/$slug.conf ]]
  prod=(docker compose -p "$slug-prod" --env-file "$project/deploy/.env.production" -f "$project/deploy/compose.yaml")
  proxy() { (cd "$edge" && docker compose "$@"); }
  check_existing() { (cd "$edge" && ./check.sh); }
  test -f "$edge/configure.py"
  test -f "$edge/add_site.py"
  check_existing
  proxy_id=$(proxy ps -q nginx)
  [[ -n $proxy_id ]]
  proxy exec -T nginx nginx -T | python3 -c '
import re
import sys
domain, slug = sys.argv[1:]
config = sys.stdin.read()
names = set()
for line in re.findall(r"server_name\s+([^;]+);", config):
    names.update(line.split())
if names & {domain, "www." + domain} or f"upstream {slug}_frontend " in config:
    sys.exit("Domain or site already configured")
' "$domain" "$slug"
  for kind in container network volume; do
    [[ -z $(docker "$kind" ls -q --filter "label=com.docker.compose.project=$slug-prod") ]] ||
      { echo "Existing $slug-prod Docker resources. Choose another slug." >&2; exit 1; }
  done
  for name in db static; do
    if docker volume inspect "${slug}-prod_$name" >/dev/null 2>&1; then
      echo "Existing volume for $slug-prod" >&2
      exit 1
    fi
  done
  python3 scripts/init-env.py --production
  "${prod[@]}" config -q
  "${prod[@]}" build backend web
  "${prod[@]}" up -d --wait --wait-timeout 90 db
  "${prod[@]}" run --rm -T backend python manage.py check
  "${prod[@]}" run --rm -T backend python manage.py migrate --noinput
  "${prod[@]}" run --rm -T backend python manage.py collectstatic --noinput
  "${prod[@]}" up -d backend web
  "${prod[@]}" exec -T backend python manage.py migrate --check
  # Only the new site is added. The proxy is validated and reloaded in place.
  (umask 022; python3 "$edge/configure.py" --add --bootstrap "$slug" "$project")
  check_existing
  proxy run --rm -T certbot certonly --non-interactive --agree-tos \
    --webroot -w /var/www/acme --cert-name "$domain" -d "$domain" -d "www.$domain"
  (umask 022; python3 "$edge/configure.py" --add "$project")
  check_existing
  [[ $(proxy ps -q nginx) == "$proxy_id" ]]
  for path in / /api/health/ /admin/login/ /static/admin/css/base.css; do
    echo "Checking $path"
    curl --retry 8 --retry-all-errors --retry-delay 2 --max-time 15 -fsS -o /dev/null "https://$domain$path"
  done
  curl -fsS "https://$domain/api/health/" | grep -F '"ok"'
  [[ $(curl -fsS -o /dev/null -w '%{redirect_url}' "https://www.$domain/") == "https://$domain/" ]]
  echo "Published https://$domain/ from $project"
}
main "$@" </dev/null
