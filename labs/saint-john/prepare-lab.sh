#!/bin/sh
set -eu

journal=/lab-data/logs/events.log
reference=/lab-data/original/events.log
ready=/run/saint-john-ready

rm -f "$ready"
mkdir -p /lab-data/logs /lab-data/original
chown learner:learner /lab-data/logs
if [ ! -f "$reference" ]; then
    printf '%s\n' 'Saint John training journal' > "$journal"
    chown learner:learner "$journal"
    ln "$journal" "$reference"
fi

su -s /bin/sh learner -c 'exec /usr/local/bin/log-writer.sh' &
writer=$!
while [ "$(wc -l < "$journal")" -lt 2 ]; do
    kill -0 "$writer"
    sleep 0.1
done

touch "$ready"
exec tail -f /dev/null
