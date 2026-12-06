#!/bin/sh
set -eu

journal=/lab-data/logs/events.log
reference=/lab-data/original/events.log
initial_entries=/lab-data/original/initial-entries
completed=/lab-data/original/writer-stopped
ready=/run/saint-john-ready

rm -f "$ready"
mkdir -p /lab-data/logs /lab-data/original
chown learner:learner /lab-data/logs
if [ ! -f "$reference" ]; then
    printf '%s\n' 'Saint John training journal' > "$journal"
    printf 'Training event at %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" >> "$journal"
    cp "$journal" "$initial_entries"
    chown learner:learner "$journal"
    ln "$journal" "$reference"
fi

if [ ! -f "$completed" ]; then
    before=$(stat -c %s "$reference")
    su -s /bin/sh learner -c 'exec /usr/local/bin/log-writer.sh' &
    writer=$!
    # Container shutdown ends this boot, without recording a learner action.
    trap 'exit 0' TERM INT
    while [ "$(stat -c %s "$reference")" -eq "$before" ]; do
        kill -0 "$writer"
        sleep 0.1
    done
    touch "$ready"
    wait "$writer" || true
    touch "$completed"
fi

touch "$ready"
exec tail -f /dev/null
