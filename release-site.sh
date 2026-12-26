#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
usage() { echo "Usage: $0 [--rollback] SLUG" >&2; exit 2; }
mode=update
if [[ ${1:-} == --rollback ]]; then
  mode=rollback
  shift
fi
[[ $# == 1 ]] || usage
slug=$1
[[ $slug =~ ^[a-z][a-z0-9_-]{0,49}$ ]] || usage
source "$root/edge/server-config.sh"
load_server_config
[[ $slug != "$PROTECTED_SLUG" ]] || { echo "The existing site is protected." >&2; exit 1; }
if [[ $mode == update ]]; then
  [[ ! -L $slug && -d $slug ]] || usage
  cd "$slug"
  [[ $(git rev-parse --show-toplevel) == "$PWD" ]] || usage
  [[ -z $(git status --porcelain) ]] || { echo "Commit the intended changes first." >&2; exit 1; }
  sha=$(git rev-parse HEAD)
  [[ $(git show "$sha:deploy/compose.yaml" | sed -n '1p') == "name: $slug-prod" ]] || usage
  if git ls-tree -r --name-only "$sha" backend frontend deploy scripts/backup.sh | grep -E '(^|/)(\.env($|\.)|backups/|node_modules/|\.next/)' >&2; then
    echo "Remove private or generated files from the release." >&2
    exit 1
  fi
  echo "Update $slug on $SERVER_HOST from commit $sha"
else
  target=$("${remote[@]}" "cat ~/sites/$slug/previous-release" </dev/null)
  [[ $target =~ ^(base|release\.[a-zA-Z0-9]{8})$ ]] || exit 1
  echo "Roll back $slug to $target on $SERVER_HOST. Database migrations are not reversed."
fi
read -rp "Type '$mode $slug' to continue: " answer
[[ $answer == "$mode $slug" ]] || { echo "Cancelled."; exit 0; }
if [[ $mode == update ]]; then
  target=$("${remote[@]}" "set -eu; umask 077; cd ~/sites/$slug; test ! -L releases; mkdir -p releases; mktemp -d releases/release.XXXXXXXX" </dev/null)
  [[ $target =~ ^releases/release\.[a-zA-Z0-9]{8}$ ]] || exit 1
  git archive "$sha" backend frontend deploy scripts/backup.sh |
    "${remote[@]}" "cd ~/sites/$slug/$target && umask 022 && tar -xf -"
  target=${target##*/}
fi
# Use this checkout's proxy helper without overwriting the server's shared tools.
tar -C "$root/edge" -cf - release.sh configure.py add_site.py |
  "${remote[@]}" "set -eu; umask 077; tools=\$(mktemp -d); trap 'rm -rf -- \"\$tools\"' EXIT
    tar -xf - -C \"\$tools\"
    bash \"\$tools/release.sh\" $mode $slug $target ${sha:-base} $PROTECTED_SLUG"
