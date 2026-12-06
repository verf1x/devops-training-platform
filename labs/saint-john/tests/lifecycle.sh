#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
export COMPOSE_PROJECT_NAME="saint-john-test-$$"

trap 'bash ./lab.sh stop >/dev/null 2>&1 || true' EXIT

in_lab() {
    docker compose exec -T --user learner lab "$@"
}

expect_check() {
    local expected_status=$1 expected_message=$2 output status=0
    output=$(in_lab check.sh 2>&1) || status=$?
    if [[ $status != "$expected_status" || $output != *"$expected_message"* ]]; then
        printf 'Expected status %s and %s; got status %s:\n%s\n' \
            "$expected_status" "$expected_message" "$status" "$output" >&2
        return 1
    fi
}

start_output=$(bash ./lab.sh start)
[[ $start_output == *'exec --user learner lab sh'* ]]

expect_check 1 '[FAIL] The test process is still running.'
writer='/bin/sh /usr/local/bin/log-writer.sh'
in_lab pkill -STOP -fx "$writer"
expect_check 1 '[FAIL] The test process is still running.'

in_lab pkill -CONT -fx "$writer"
in_lab pkill -TERM -fx "$writer"
expect_check 0 '[PASS] The test process has stopped.'
bash ./lab.sh start
expect_check 0 '[PASS] The journal size is stable.'
docker compose stop
bash ./lab.sh start
expect_check 0 '[PASS] The journal size is stable.'

in_lab sh -c 'head -n 1 /lab-data/logs/events.log > /tmp/header && cat /tmp/header > /lab-data/logs/events.log'
expect_check 1 '[FAIL] Initial journal entries are missing or changed.'
in_lab rm /lab-data/logs/events.log
expect_check 1 '[FAIL] The original journal is missing or was replaced.'
docker compose exec -T lab mv /lab-data/original/events.log /lab-data/original/unavailable
expect_check 2 '[ERROR] Self-check unavailable.'

bash ./lab.sh reset
expect_check 1 '[FAIL] The journal size changed.'
bash ./lab.sh stop
remaining_containers=$(docker compose ps -aq)
remaining_volumes=$(docker volume ls -q --filter "label=com.docker.compose.project=$COMPOSE_PROJECT_NAME")
[[ -z $remaining_containers && -z $remaining_volumes ]]

bash ./lab.sh start
expect_check 1 '[FAIL] The test process is still running.'
printf '%s\n' 'Saint John lifecycle passed.'
