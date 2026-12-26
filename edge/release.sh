#!/usr/bin/env bash
set -euo pipefail
umask 077
tools=$(cd "$(dirname "$0")" && pwd)

# Keep the active site's Compose settings and credentials outside release archives.
prod() {
  docker compose -p "$slug-prod" --env-file "$project/deploy/.env.production" \
    -f "$project/deploy/compose.yaml" -f "$project/releases/$1/images.yaml" "${@:2}"
}

record_images() {
  local version=$1 service image
  local dir=$project/releases/$version
  printf 'services:\n' > "$dir/images.yaml"
  for service in backend web; do
    image="$slug-prod-$service:$version"
    printf '  %s:\n    image: %s\n' "$service" "$image" >> "$dir/images.yaml"
    if [[ $version == base ]]; then
      docker image tag "$(docker inspect -f '{{.Image}}' "$slug-prod-$service-1")" "$image"
    fi
    docker image inspect -f '{{.Id}}' "$image" > "$dir/$service.id"
  done
}

verify_images() {
  local version=$1 service image
  for service in backend web; do
    image="$slug-prod-$service:$version"
    docker image inspect -f '{{.Id}}' "$image" | cmp - "$project/releases/$version/$service.id" || return 1
    if [[ ${2:-} == running ]]; then
      docker inspect -f '{{.Image}}' "$slug-prod-$service-1" | cmp - "$project/releases/$version/$service.id" || return 1
    fi
  done
}

check_sites() {
  local config host
  (cd "$edge" && ./check.sh) || return 1
  for config in "$edge"/sites/*.conf; do
    host=$(awk '$1=="server_name" {print $2; exit}' "$config")
    [[ $host =~ ^[a-z0-9.-]+$ ]] || return 1
    grep -q 'listen 443 ssl;' "$config" || return 1
    echo "Checking $host"
    curl --max-time 12 -fsS -o /dev/null "https://$host/" || return 1
    curl --max-time 12 -fsS "https://$host/api/health/" | grep -Fq '"ok"' || return 1
    curl --max-time 12 -fsS -o /dev/null "https://$host/admin/login/" || return 1
    curl --max-time 12 -fsS -o /dev/null "https://$host/static/admin/css/base.css" || return 1
    [[ $(curl --max-time 12 -fsS -o /dev/null -w '%{redirect_url}' "https://www.$host/") == "https://$host/" ]] || return 1
  done
}

activate() {
  local version=$1
  verify_images "$version" || return 1
  prod "$version" run --rm -T --no-deps --pull never backend python manage.py migrate --check || return 1
  prod "$version" run --rm -T --no-deps --pull never backend python manage.py collectstatic --clear --noinput || return 1
  prod "$version" up -d --no-deps --no-build --pull never backend web || return 1
  verify_images "$version" running || return 1
  (umask 022; python3 "$tools/configure.py" --edge-root "$edge" --add "$project") || return 1
  for attempt in {1..9}; do
    if check_sites; then
      return 0
    fi
    sleep 2
  done
  return 1
}

main() {
  mode=$1 slug=$2 target=$3 sha=$4 protected_slug=$5
  [[ $mode == update || $mode == rollback ]]
  [[ $slug =~ ^[a-z][a-z0-9_-]{0,49}$ && -n $protected_slug && $slug != "$protected_slug" ]]
  [[ $target =~ ^(base|release\.[a-zA-Z0-9]{8})$ ]]
  sites=$HOME/sites
  project=$sites/$slug
  edge=$HOME/edge
  [[ ! -L $sites && ! -L $project && ! -L $project/releases && -d $project ]]
  unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES COMPOSE_REMOVE_ORPHANS
  exec 9>"$sites/.provision.lock"
  flock -n 9 || { echo "Another site operation is running." >&2; exit 1; }
  cd "$project"
  [[ $(head -1 deploy/compose.yaml) == "name: $slug-prod" ]]
  [[ -f deploy/.env.production && -f $edge/sites/$slug.conf ]]
  cmp deploy/site.conf "$edge/sites/$slug.conf"
  check_sites
  mkdir -p releases
  if [[ ! -f deployed-release ]]; then
    [[ $mode == update ]]
    mkdir releases/base
    record_images base
    echo base > deployed-release
  fi
  current=$(cat deployed-release)
  [[ $current =~ ^(base|release\.[a-zA-Z0-9]{8})$ && $current != "$target" ]]
  verify_images "$current" running
  if [[ $mode == update ]]; then
    [[ $target != base && $sha =~ ^[a-f0-9]{40}$ ]]
    candidate=$project/releases/$target
    [[ ! -L $candidate && -d $candidate && ! -e $candidate/images.yaml ]]
    cmp deploy/compose.yaml "$candidate/deploy/compose.yaml"
    cmp deploy/site.conf "$candidate/deploy/site.conf"
    echo "$sha" > "$candidate/commit"
    docker build -f "$candidate/deploy/backend.Dockerfile" -t "$slug-prod-backend:$target" "$candidate/backend"
    docker build -f "$candidate/deploy/frontend.Dockerfile" -t "$slug-prod-web:$target" "$candidate/frontend"
    record_images "$target"
    backup=$candidate/scripts/backup.sh
  else
    [[ $(cat previous-release) == "$target" ]]
    backup=$project/releases/$current/scripts/backup.sh
    if [[ ! -f $backup ]]; then backup=$project/releases/$target/scripts/backup.sh; fi
  fi
  verify_images "$target"
  prod "$target" run --rm -T --no-deps --pull never backend python manage.py check
  COMPOSE_PROJECT_NAME="$slug-prod" COMPOSE_FILE="$project/deploy/compose.yaml" \
    COMPOSE_ENV_FILES="$project/deploy/.env.production" sh "$backup"
  if [[ $mode == update ]]; then
    prod "$target" run --rm -T --no-deps --pull never backend python manage.py migrate --noinput
  fi
  if ! activate "$target"; then
    echo "Activation failed. Attempting to restore $current." >&2
    if activate "$current"; then
      echo "Restored $current. Database migrations were not reversed." >&2
    else
      echo "Automatic recovery failed. Inspect the site and database before retrying." >&2
    fi
    exit 1
  fi
  echo "$current" > previous-release.tmp
  echo "$target" > deployed-release.tmp
  mv previous-release.tmp previous-release
  mv deployed-release.tmp deployed-release
  echo "Active release for $slug: $target"
}
main "$@" </dev/null
