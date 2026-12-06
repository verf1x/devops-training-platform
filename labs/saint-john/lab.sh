#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || ! ${1:-} =~ ^(start|reset|stop)$ ]]; then
    printf '%s\n' 'Usage: bash ./lab.sh {start|reset|stop}' >&2
    exit 2
fi

if ! command -v docker >/dev/null || ! docker compose version >/dev/null 2>&1; then
    printf '%s\n' 'Docker Compose is unavailable. Follow the Docker setup in README.md.' >&2
    exit 1
fi

if ! engine=$(docker info --format '{{.OSType}}' 2>/dev/null) || [[ $engine != linux ]]; then
    printf '%s\n' 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.' >&2
    exit 1
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
if [[ $1 == reset || $1 == stop ]]; then
    docker compose -f compose.yaml down --volumes
fi

if [[ $1 != stop ]]; then
    docker compose -f compose.yaml up --detach --wait
    printf '%s\n' 'From the package directory, connect with:' '  docker compose -f compose.yaml exec --user learner lab sh'
fi
