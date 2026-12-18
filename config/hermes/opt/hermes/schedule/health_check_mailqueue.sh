#!/bin/bash
# Number of messages in the Postfix queue, for schedule/health_check_mailqueue.cfm
# and the Health Checks card on System Notifications. postqueue -j prints one
# line per message; an empty queue gives 0. (The old count took every mailq line
# starting with a letter or digit, so "Mail queue is empty" counted as 1.)
# Prints error=... instead of a number when Postfix cannot be queried.
set -o pipefail
if ! out=$(/usr/local/bin/docker exec hermes_postfix_dkim /usr/sbin/postqueue -j 2>/dev/null); then
    echo "error=the mail queue could not be read from hermes_postfix_dkim"
    exit 1
fi
printf '%s\n' "$out" | grep -c '"queue_id"' || true
