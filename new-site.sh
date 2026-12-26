#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
usage() {
  echo "Usage: $0 [--deploy] SLUG DOMAIN 'Project name' [FRONTEND_PORT BACKEND_PORT]" >&2
  exit 2
}
publish=false
if [[ ${1:-} == --deploy ]]; then
  publish=true
  shift
fi
[[ $# == 3 || $# == 5 ]] || usage
slug=$1
domain=$2
name=$3
[[ $slug =~ ^[a-z][a-z0-9_-]{0,49}$ ]] || usage
[[ $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ && ${#domain} -le 249 ]] || usage
case "$domain" in
  *.invalid|*.test|*.localhost|*.example) echo "Choose a separate production domain." >&2; exit 2 ;;
esac
[[ ! -e $slug && ! -L $slug ]] || { echo "Project already exists: $slug" >&2; exit 1; }
if "$publish"; then
  source "$root/edge/server-config.sh"
  load_server_config
  if [[ $slug == "$PROTECTED_SLUG" || $domain == "$PROTECTED_DOMAIN" || $domain == *."$PROTECTED_DOMAIN" ]]; then
    echo "The existing site is protected." >&2
    exit 1
  fi
  server=$(getent ahostsv4 "$SERVER_HOST" | awk '{print $1}' | sort -u)
  [[ $server =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || { echo "Expected one server IPv4 address." >&2; exit 1; }
  for host in "$domain" "www.$domain"; do
    addresses=$(getent ahostsv4 "$host" | awk '{print $1}' | sort -u)
    [[ $addresses == "$server" ]] || { echo "$host must point to $server before deployment." >&2; exit 1; }
  done
  echo "Publish the new starter at https://$domain/ and www.$domain on $SERVER_HOST?"
  read -rp "Type the domain to continue: " answer
  [[ $answer == "$domain" ]] || { echo "Deployment cancelled."; exit 0; }
fi
"$root/create.sh" --no-input "project_slug=$slug" "project_name=$name" "production_domain=$domain" \
  "frontend_port=${4:-3001}" "backend_port=${5:-8001}"
echo "Created $PWD/$slug"
if ! "$publish"; then
  echo "To start locally: cd $slug && docker compose up -d --build"
  exit 0
fi
# Only the generated application and production files are uploaded.
"${remote[@]}" "set -eu; umask 077; test ! -L ~/sites; mkdir -p ~/sites; mkdir ~/sites/$slug"
tar -C "$slug" --exclude='.env*' --exclude='__pycache__' --exclude='node_modules' --exclude='.next' \
  -cf - backend frontend deploy scripts/init-env.py |
  "${remote[@]}" "test ! -L ~/sites && test ! -L ~/sites/$slug && cd ~/sites/$slug && umask 022 && tar -xf -"
"${remote[@]}" "bash -s -- $slug $domain $PROTECTED_SLUG $PROTECTED_DOMAIN" < "$root/edge/provision.sh"
