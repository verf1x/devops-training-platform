#!/bin/sh
set -eu

journal=/lab-data/logs/events.log
reference=/lab-data/original/events.log
initial_entries=/lab-data/original/initial-entries
failed=0

unavailable() {
    printf '[ERROR] Self-check unavailable. %s\n' "$1" >&2
    exit 2
}

[ -r "$reference" ] && [ -r "$initial_entries" ] ||
    unavailable 'The original journal reference is missing or unreadable.'

if [ -f "$journal" ] && [ "$journal" -ef "$reference" ]; then
    initial_lines=$(wc -l < "$initial_entries") || unavailable 'Could not read the initial entries.'
    expected=$(cat "$initial_entries") || unavailable 'Could not read the initial entries.'
    actual=$(head -n "$initial_lines" "$journal") || unavailable 'Could not read the journal.'
    if [ "$actual" = "$expected" ]; then
        printf '%s\n' '[PASS] The original journal is intact.'
    else
        printf '%s\n' '[FAIL] Initial journal entries are missing or changed.'
        failed=1
    fi

    before=$(stat -c %s "$journal") || unavailable 'Could not measure the journal.'
    sleep 2
    if [ -f "$journal" ] && [ "$journal" -ef "$reference" ]; then
        after=$(stat -c %s "$journal") || unavailable 'Could not measure the journal again.'
        if [ "$before" = "$after" ]; then
            printf '%s\n' '[PASS] The journal size is stable.'
        else
            printf '%s\n' '[FAIL] The journal size changed.'
            failed=1
        fi
    else
        printf '%s\n' '[FAIL] The original journal disappeared during the check.'
        failed=1
    fi
else
    printf '%s\n' '[FAIL] The original journal is missing or was replaced.'
    failed=1
fi

if pgrep -fx '/bin/sh /usr/local/bin/log-writer.sh' > /dev/null; then
    printf '%s\n' '[FAIL] The test process is still running.'
    failed=1
else
    [ "$?" -eq 1 ] || unavailable 'Could not inspect running processes.'
    printf '%s\n' '[PASS] The test process has stopped.'
fi

exit "$failed"
