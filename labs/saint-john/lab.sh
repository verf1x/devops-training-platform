#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || ! ${1:-} =~ ^(start|reset|stop)$ ]]; then
    printf '%s\n' 'Usage: bash ./lab.sh {start|reset|stop}' >&2
    exit 2
fi

if ! command -v docker >/dev/null || ! docker compose version >/dev/null 2>&1; then
    printf '%s\n' 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.' >&2
    exit 1
fi

if ! compose_help=$(docker compose up --help 2>/dev/null) || [[ $compose_help != *'--wait '* ]]; then
    printf '%s\n' 'Compose does not support up --wait. Update Docker Compose v2.' >&2
    exit 1
fi

if ! engine=$(docker info --format '{{.OSType}}' 2>/dev/null) || [[ $engine != linux ]]; then
    printf '%s\n' 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.' >&2
    exit 1
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
project=${COMPOSE_PROJECT_NAME:-saint-john}
if [[ ! $project =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
    printf '%s\n' 'COMPOSE_PROJECT_NAME must start with a lowercase letter or digit and use lowercase letters, digits, hyphens or underscores.' >&2
    exit 2
fi
compose=(docker compose --project-name "$project" -f compose.yaml)

# Serialize lifecycle commands for the same project in this package directory.
lock=".saint-john-$project.lock"
if ! mkdir -- "$lock"; then
    printf 'Could not lock instance %s. Check whether another lifecycle command is using it.\n' "$project" >&2
    exit 1
fi
trap 'rmdir -- "$lock"' EXIT

list_resources() {
    local project_filter="label=com.docker.compose.project=$project"
    case $1 in
        container)
            docker container ls --all --quiet --no-trunc --filter "$project_filter" \
                --filter 'label=com.docker.compose.service=lab' \
                --filter 'label=com.docker.compose.container-number=1'
            ;;
        volume)
            docker volume ls --quiet --filter "$project_filter" \
                --filter 'label=com.docker.compose.volume=journal'
            ;;
    esac
}

rollback_resources() {
    local kind=$1 before=$2 current item
    if ! current=$(list_resources "$kind"); then
        printf 'Could not inspect %ss for instance %s. Check Docker before retrying.\n' "$kind" "$project" >&2
        return
    fi
    while IFS= read -r item; do
        if [[ -z $item || $'\n'$before$'\n' == *$'\n'"$item"$'\n'* ]]; then
            continue
        fi
        if [[ $kind == container ]]; then
            docker container rm --force "$item" >/dev/null || true
        else
            docker volume rm "$item" >/dev/null || true
        fi
    done <<< "$current"

    if ! current=$(list_resources "$kind"); then
        printf 'Could not verify removal of %ss for instance %s. Check Docker before retrying.\n' "$kind" "$project" >&2
        return
    fi
    while IFS= read -r item; do
        if [[ -n $item && $'\n'$before$'\n' != *$'\n'"$item"$'\n'* ]]; then
            printf 'Remaining %s for instance %s: %s\n' "$kind" "$project" "$item" >&2
        fi
    done <<< "$current"
}

start_compose() {
    local deadline=$((SECONDS + timeout)) child interrupted=0 result=0 wait_status=0
    # Job control gives the CLI and its Compose plugin a process group.
    set -m
    trap 'interrupted=130' INT
    trap 'interrupted=143' TERM
    "${compose[@]}" up --build --no-recreate --detach --wait &
    child=$!
    while kill -0 -- "-$child" 2>/dev/null; do
        if (( SECONDS >= deadline || interrupted )); then
            result=${interrupted}
            if (( result == 0 )); then
                result=124
            fi
            kill -TERM -- "-$child" 2>/dev/null || true
            sleep 1
            kill -KILL -- "-$child" 2>/dev/null || true
            break
        fi
        sleep 0.2
    done
    wait "$child" || wait_status=$?
    if (( result == 0 )); then
        result=$wait_status
    fi
    trap - INT TERM
    set +m
    return "$result"
}

if [[ $1 != stop ]]; then
    timeout=${SAINT_JOHN_START_TIMEOUT_SECONDS:-120}
    if [[ ! $timeout =~ ^[1-9][0-9]{0,2}$ ]] || (( timeout > 900 )); then
        printf '%s\n' 'SAINT_JOHN_START_TIMEOUT_SECONDS must be an integer from 1 to 900.' >&2
        exit 2
    fi
fi

if [[ $1 == reset || $1 == stop ]]; then
    "${compose[@]}" down --volumes
fi

if [[ $1 != stop ]]; then
    if ! existing_containers=$(list_resources container) || ! existing_volumes=$(list_resources volume); then
        printf 'Could not record resources for instance %s. Check Docker and retry.\n' "$project" >&2
        exit 1
    fi
    if start_compose; then
        printf 'From the package directory, connect with:\n  docker compose --project-name %s -f compose.yaml exec --user learner lab sh\n' "$project"
    else
        status=$?
        if (( status == 124 )); then
            printf 'Start timed out after %s seconds for instance %s.\n' "$timeout" "$project" >&2
        else
            printf 'Start failed for instance %s (exit %s). See the Compose error above.\n' "$project" "$status" >&2
        fi
        rollback_resources container "$existing_containers"
        rollback_resources volume "$existing_volumes"
        exit "$status"
    fi
fi
