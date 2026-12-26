#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
image=local/django-starter-cookiecutter:2.7.1
docker image inspect "$image" >/dev/null 2>&1 || docker build -t "$image" - < "$root/Dockerfile"
flags=""
if [ -t 0 ]; then flags="-it"; fi
exec docker run --rm $flags --network none --user "$(id -u):$(id -g)" \
    -v "$root:/template:ro" -v "$PWD:/out" -w /out "$image" /template "$@"
