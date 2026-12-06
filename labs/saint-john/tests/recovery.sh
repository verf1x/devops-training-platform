#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
target="saint-john-recovery-$$"
neighbor="saint-john-neighbor-$$"
stalled_project="saint-john-timeout-$$"
conflict="$target-lab-1"
holder="$stalled_project-holder"
stalled_package=$(mktemp -d)
startup_pid=

cleanup() {
    if [[ -n $startup_pid ]]; then
        kill -TERM "$startup_pid" 2>/dev/null || true
        wait "$startup_pid" 2>/dev/null || true
    fi
    docker container rm --force "$conflict" "$holder" >/dev/null 2>&1 || true
    COMPOSE_PROJECT_NAME=$target bash ./lab.sh stop >/dev/null 2>&1 || true
    COMPOSE_PROJECT_NAME=$neighbor bash ./lab.sh stop >/dev/null 2>&1 || true
    COMPOSE_PROJECT_NAME=$stalled_project bash "$stalled_package/lab.sh" stop >/dev/null 2>&1 || true
    rm -rf -- "$stalled_package"
}
trap cleanup EXIT

COMPOSE_PROJECT_NAME=$neighbor bash ./lab.sh start
docker compose -p "$neighbor" exec -T --user learner lab touch /lab-data/logs/neighbor
docker container create --name "$conflict" devops-training/saint-john:local >/dev/null

status=0
output=$(COMPOSE_PROJECT_NAME=$target bash ./lab.sh start 2>&1) || status=$?
if (( status == 0 )) || [[ $output != *"$conflict"* ]]; then
    printf 'Expected the startup conflict, got status %s:\n%s\n' "$status" "$output" >&2
    exit 1
fi

volumes=$(docker volume ls -q --filter "label=com.docker.compose.project=$target")
if [[ -n $volumes ]]; then
    printf 'Failed start left these volumes: %s\n' "$volumes" >&2
    exit 1
fi

docker container inspect "$conflict" >/dev/null
docker container rm "$conflict" >/dev/null
docker compose -p "$neighbor" exec -T --user learner lab test -f /lab-data/logs/neighbor

COMPOSE_PROJECT_NAME=$target bash ./lab.sh start
target_container=$(docker compose -p "$target" ps -q lab)
docker container update --cpus 1 --memory 256m --memory-swap 512m --pids-limit 128 "$target_container" >/dev/null
docker compose -p "$target" exec -T --user learner lab touch /lab-data/logs/resumed
COMPOSE_PROJECT_NAME=$target bash ./lab.sh start
[[ $(docker compose -p "$target" ps -q lab) == "$target_container" ]]
docker compose -p "$target" exec -T --user learner lab test -f /lab-data/logs/resumed
runtime=$(docker container inspect --format \
    '{{.HostConfig.NetworkMode}} {{.HostConfig.NanoCpus}} {{.HostConfig.Memory}} {{.HostConfig.PidsLimit}} {{range .Mounts}}{{.Type}}:{{.Destination}}{{end}}' "$target_container")
[[ $runtime == 'none 500000000 134217728 64 volume:/lab-data' ]]
COMPOSE_PROJECT_NAME=$target bash ./lab.sh reset
docker compose -p "$neighbor" exec -T --user learner lab test -f /lab-data/logs/neighbor
COMPOSE_PROJECT_NAME=$target bash ./lab.sh stop
docker compose -p "$neighbor" exec -T --user learner lab test -f /lab-data/logs/neighbor

# Reuse the built image so this exercises a health timeout even if the registry is slow.
cp lab.sh "$stalled_package/"
tr -d '\r' < compose.yaml |
    sed -e '/^    build: \.$/d' -e 's@/run/saint-john-ready@/run/never-ready@' -e 's/retries: 10/retries: 100/' \
        > "$stalled_package/compose.yaml"
stalled_log="$stalled_package/start.log"
COMPOSE_PROJECT_NAME=$stalled_project SAINT_JOHN_START_TIMEOUT_SECONDS=15 \
    bash "$stalled_package/lab.sh" start > "$stalled_log" 2>&1 &
startup_pid=$!

stalled_volume="${stalled_project}_journal"
while ! docker volume inspect "$stalled_volume" >/dev/null 2>&1; do
    if ! kill -0 "$startup_pid" 2>/dev/null; then
        cat "$stalled_log" >&2
        exit 1
    fi
    sleep 0.2
done

# A separate stopped container keeps the new lab volume in use during cleanup.
docker container create --name "$holder" --label "com.docker.compose.project=$stalled_project" \
    --label 'com.docker.compose.service=lab' --mount "type=volume,source=$stalled_volume,target=/held" \
    devops-training/saint-john:local >/dev/null
status=0
output=$(COMPOSE_PROJECT_NAME=$stalled_project bash ./lab.sh stop 2>&1) || status=$?
[[ $status == 1 && $output == *'locked by another lifecycle command'* ]]

status=0
wait "$startup_pid" || status=$?
startup_pid=
if (( status != 124 )) || ! grep -Fq 'Start timed out after 15 seconds' "$stalled_log" ||
    ! grep -Eq 'Container .* (Created|Started)' "$stalled_log" ||
    ! grep -Fq "Remaining volume for instance $stalled_project: $stalled_volume" "$stalled_log"; then
    printf 'Expected timeout and the remaining volume, got status %s:\n' "$status" >&2
    cat "$stalled_log" >&2
    docker volume inspect --format '{{json .Labels}}' "$stalled_volume" >&2 || true
    docker container inspect --format '{{json .Mounts}}' "$holder" >&2 || true
    exit 1
fi

containers=$(docker container ls -aq --filter "label=com.docker.compose.project=$stalled_project" \
    --filter 'label=com.docker.compose.container-number=1')
[[ -z $containers ]]
docker container inspect "$holder" >/dev/null
docker container rm "$holder" >/dev/null
docker volume rm "$stalled_volume" >/dev/null
docker compose -p "$neighbor" exec -T --user learner lab test -f /lab-data/logs/neighbor

mkdir "$stalled_package/bin"
real_docker=$(command -v docker)
cat > "$stalled_package/bin/docker" <<'DOCKER'
#!/usr/bin/env bash
if [[ $1 == info ]]; then
    exec sleep 30
fi
exec "$SAINT_JOHN_TEST_DOCKER" "$@"
DOCKER
chmod +x "$stalled_package/bin/docker"
status=0
output=$(PATH="$stalled_package/bin:$PATH" SAINT_JOHN_TEST_DOCKER=$real_docker \
    COMPOSE_PROJECT_NAME=$stalled_project SAINT_JOHN_START_TIMEOUT_SECONDS=3 \
    bash ./lab.sh start 2>&1) || status=$?
[[ $status == 124 && $output == *'Start timed out after 3 seconds'* && $output == *'Docker Engine'* ]]

printf '%s\n' 'Saint John recovery, limits and neighboring instance passed.'
