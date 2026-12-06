#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || ! ${1:-} =~ ^(start|reset|stop)$ ]]; then
    printf '%s\n' 'Usage: bash ./lab.sh {start|reset|stop}' >&2
    exit 2
fi
action=$1
timeout=120
if [[ $action != stop ]]; then
    timeout=${SAINT_JOHN_START_TIMEOUT_SECONDS:-120}
    if [[ ! $timeout =~ ^[1-9][0-9]{0,2}$ ]] || (( timeout > 900 )); then
        printf '%s\n' 'SAINT_JOHN_START_TIMEOUT_SECONDS must be an integer from 1 to 900.' >&2
        exit 2
    fi
fi
deadline=$((SECONDS + timeout))
project=${COMPOSE_PROJECT_NAME:-saint-john}
if [[ ! $project =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
    printf '%s\n' 'COMPOSE_PROJECT_NAME must start with a lowercase letter or digit and use lowercase letters, digits, hyphens or underscores.' >&2
    exit 2
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
compose=(compose --project-name "$project" -f compose.yaml)
export SAINT_JOHN_ATTEMPT="$$-$RANDOM-$RANDOM-$RANDOM"
attempt_label="org.devops-training.saint-john.attempt=$SAINT_JOHN_ATTEMPT"
lock_label="org.devops-training.saint-john.lock-owner=$SAINT_JOHN_ATTEMPT"
journal="${project}_journal"
lock="${project}_saint_john_lock"
claim_started=0
attempt_started=0

run_docker() (
    local child interrupted=0 result=0
    (( SECONDS < deadline )) || return 124
    # Keep Docker's stderr visible and suppress Bash's job-control notices.
    exec 3>&2 2>/dev/null
    set -m
    trap 'interrupted=130' INT
    trap 'interrupted=143' TERM
    docker "$@" 2>&3 3>&- &
    child=$!
    while kill -0 -- "-$child" 2>/dev/null; do
        if (( SECONDS >= deadline || interrupted )); then
            result=${interrupted:-0}
            if (( result == 0 )); then result=124; fi
            kill -TERM -- "-$child" 2>/dev/null || true
            sleep 0.5
            kill -KILL -- "-$child" 2>/dev/null || true
            sleep 0.2
            if kill -0 -- "-$child" 2>/dev/null; then
                printf 'Could not stop Docker process group %s. Verify that it has exited before retrying.\n' "$child" >&3
                return 125
            fi
            break
        fi
        sleep 0.1
    done
    if (( result == 0 )); then
        wait "$child" 2>/dev/null
    else
        wait "$child" 2>/dev/null || true
        return "$result"
    fi
)

fail() {
    local status=$1
    if (( status == 124 )); then
        printf 'Start timed out after %s seconds for instance %s. %s\n' "$timeout" "$project" "$2" >&2
    else
        printf '%s\n' "$2" >&2
    fi
    exit "$status"
}

rollback() {
    local ids id
    if ids=$(run_docker container ls --all --quiet --no-trunc --filter "label=$attempt_label"); then
        for id in $ids; do
            run_docker container rm --force "$id" >/dev/null ||
                printf 'Remaining container for instance %s: %s\n' "$project" "$id" >&2
        done
    else
        printf 'Could not verify container cleanup for instance %s. Inspect containers with label %s.\n' "$project" "$attempt_label" >&2
    fi
    if ids=$(run_docker volume ls --quiet --filter "label=$attempt_label"); then
        if [[ $ids == "$journal" ]]; then
            run_docker volume rm "$journal" >/dev/null ||
                printf 'Remaining volume for instance %s: %s\n' "$project" "$journal" >&2
        fi
    else
        printf 'Could not verify cleanup of volume %s. Check Docker before retrying.\n' "$journal" >&2
    fi
}

finish() {
    local status=$? owned
    if (( status == 125 && claim_started )); then
        printf 'Instance lock retained: %s. Check the Docker process and resources before removing it.\n' "$lock" >&2
        return
    fi
    if (( status != 0 && attempt_started )); then
        deadline=$((SECONDS + 20))
        rollback
    fi
    if (( claim_started )); then
        deadline=$((SECONDS + 5))
        if ! owned=$(run_docker volume ls --quiet --filter "label=$lock_label"); then
            printf 'Could not verify instance lock %s. Check Docker before retrying.\n' "$lock" >&2
        elif [[ $owned == "$lock" ]]; then
            run_docker volume rm "$lock" >/dev/null ||
                printf 'Could not remove instance lock %s.\n' "$lock" >&2
        fi
    fi
}
trap finish EXIT

find_journal() {
    run_docker volume ls --quiet --filter "label=com.docker.compose.project=$project" \
        --filter 'label=com.docker.compose.volume=journal'
}

command -v docker >/dev/null ||
    fail 1 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.'
run_docker compose version >/dev/null 2>&1 ||
    fail "$?" 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.'
compose_help=$(run_docker compose up --help) ||
    fail "$?" 'Could not read Compose options. Check Docker and retry.'
if [[ $compose_help != *'--wait '* ]]; then
    fail 1 'Compose does not support up --wait. Update Docker Compose v2.'
fi
engine=$(run_docker info --format '{{.OSType}}' 2>/dev/null) ||
    fail "$?" 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.'
if [[ $engine != linux ]]; then
    fail 1 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.'
fi

claim_started=1
run_docker volume create --label "$lock_label" "$lock" >/dev/null ||
    fail "$?" "Could not create instance lock $lock."
owned=$(run_docker volume ls --quiet --filter "label=$lock_label") ||
    fail "$?" "Could not verify instance lock $lock."
if [[ $owned != "$lock" ]]; then
    fail 1 "Instance $project is locked by another lifecycle command. Check lock $lock before retrying."
fi

if [[ $action == reset || $action == stop ]]; then
    run_docker "${compose[@]}" down ||
        fail "$?" "Could not remove resources for instance $project."
    owned=$(find_journal) || fail "$?" "Could not verify volume $journal."
    if [[ $owned == "$journal" ]]; then
        run_docker volume rm "$journal" >/dev/null || fail "$?" "Could not remove volume $journal."
    fi
fi
if [[ $action != stop ]]; then
    attempt_started=1
    # Docker preserves labels when the volume name already exists.
    run_docker volume create --label "com.docker.compose.project=$project" \
        --label 'com.docker.compose.volume=journal' --label "$attempt_label" "$journal" >/dev/null ||
        fail "$?" "Could not prepare volume $journal."
    owned=$(find_journal) || fail "$?" "Could not verify volume $journal."
    if [[ $owned != "$journal" ]]; then
        fail 1 "Volume $journal is not assigned to this instance. Choose a different project name."
    fi
    run_docker "${compose[@]}" up --build --no-recreate --detach --wait ||
        fail "$?" "Start failed for instance $project. See the Docker error above."
    container=$(run_docker "${compose[@]}" ps --quiet lab) ||
        fail "$?" "Could not identify the container for instance $project."
    run_docker container update --cpus 0.5 --memory 128m --memory-swap 256m --pids-limit 64 "$container" >/dev/null ||
        fail "$?" "Could not apply resource limits for instance $project."
    printf 'From the package directory, connect with:\n  docker compose --project-name %s -f compose.yaml exec --user learner lab sh\n' "$project"
fi
