#!/bin/sh
set -eu

exec >> /lab-data/logs/events.log
while :; do
    printf 'Training event at %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    sleep 1
done
