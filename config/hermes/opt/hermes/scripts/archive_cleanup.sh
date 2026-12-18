#!/bin/bash
# Mail archive cleanup, the disk side. Called by schedule/archive_cleanup.cfm,
# which deletes the matching database rows between the two steps.
#
#   archive_cleanup.sh usage
#       usage=<percent>
#   archive_cleanup.sh plan <target percent> <minimum age in days>
#       Works out how much must go to bring the disk down to the target, and the
#       cutoff time that frees that much, oldest mail first. Deletes nothing.
#       usage= need= cutoff= files= bytes= enough=
#       cutoff is a Unix time, 0 when nothing can be deleted. enough=0 means the
#       minimum age stops the target from being reached.
#   archive_cleanup.sh delete <cutoff>
#       Deletes every archived file last changed before the cutoff.
#       files= usage=
#
# The amount is measured, not a fixed number of days, so it fits any mail volume.
# /mnt/data/amavis is the archive volume inside hermes_commandbox. /mnt/data
# itself is not a mount there: measuring it reports the Docker disk instead.

set -uo pipefail
export LC_ALL=C
ARCHIVE="${HERMES_ARCHIVE_DIR:-/mnt/data/amavis}"

die() { echo "error=$*"; exit 1; }
is_number() { [[ "${1:-}" =~ ^[0-9]{1,12}$ ]]; }

[[ -d "$ARCHIVE" ]] || die "the archive folder is missing"

usage() { df --output=pcent "$ARCHIVE" | tail -n 1 | tr -dc '0-9'; }

case "${1:-}" in
usage)
    echo "usage=$(usage)"
    ;;

plan)
    is_number "${2:-}" && (( 10#$2 >= 1 && 10#$2 <= 99 )) || die "bad target"
    is_number "${3:-}" && (( 10#$3 >= 1 )) || die "bad minimum age"
    target=$((10#$2))
    limit=$(( $(date +%s) - 10#$3 * 86400 ))

    # Percent as df counts it: used / (used + available).
    read -r used avail < <(df -B1 --output=used,avail "$ARCHIVE" | tail -n 1)
    [[ "$used" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ ]] || die "cannot read the disk usage"
    need=$(( used - (used + avail) / 100 * target ))
    (( need > 0 )) || need=0

    # Oldest first, adding up the space each file really takes (%b, 512-byte
    # blocks). Files younger than the minimum age are never listed.
    result=$(find "$ARCHIVE" -type f ! -newermt "@$limit" -printf '%T@ %b\n' \
        | sort -n \
        | awk -v need="$need" '
            BEGIN { cutoff = 0 }
            sum >= need { next }
            { sum += $2 * 512; n++; cutoff = int($1) + 1 }
            END { printf "cutoff=%.0f\nfiles=%d\nbytes=%.0f\nenough=%d\n", cutoff, n, sum, (sum >= need) }') \
        || die "cannot list the archive"
    echo "usage=$(usage)"
    echo "need=$need"
    echo "$result"
    ;;

delete)
    is_number "${2:-}" && (( 10#$2 > 0 )) || die "bad cutoff"
    n=$(find "$ARCHIVE" -type f ! -newermt "@$((10#$2))" -printf 'x\n' -delete | wc -l) \
        || die "some files could not be deleted"
    echo "files=$n"
    echo "usage=$(usage)"
    ;;

*)
    die "usage: archive_cleanup.sh usage | plan <target percent> <days> | delete <cutoff>"
    ;;
esac
