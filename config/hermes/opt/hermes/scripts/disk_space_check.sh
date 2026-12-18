#!/bin/bash
# Disk Space Health Check, the measuring side. Called by
# schedule/health_check_disk.cfm in hermes_commandbox.
#
# Prints one line per storage area that is present:
#   <area>|<device>|<percent used>|<size KB>|<available KB>
# Areas: system data archive vmail nextcloud. The probe paths are the same ones
# the dashboard uses. /mnt/data itself is not a mount in this container, so each
# area is measured through a path that lives on it. Several areas can share one
# disk; the caller groups them by device. The device number is used, not the
# filesystem name: two separate disks can both be called tmpfs or overlay.
#
# HERMES_DISK_PROBES overrides the list for tests: "area=path area=path ...".

set -uo pipefail
export LC_ALL=C

if [[ -n "${HERMES_DISK_PROBES:-}" ]]; then
    read -r -a probes <<< "$HERMES_DISK_PROBES"
else
    if [[ -d /host/root ]]; then system=/host/root; else system=/; fi
    probes=(
        "system=$system"
        "data=/mnt/data/sieve"
        "archive=/mnt/data/amavis"
        "vmail=/mnt/data/vmail"
        "nextcloud=/mnt/data/nextcloud"
    )
fi

found=0
for probe in "${probes[@]}"; do
    area="${probe%%=*}"
    path="${probe#*=}"
    [[ -d "$path" ]] || continue
    line=$(df -k --output=source,pcent,size,avail "$path" 2>/dev/null | tail -n 1) || continue
    read -r _ pcent size avail <<< "$line"
    dev=$(stat -c %d "$path" 2>/dev/null) || continue
    pcent="${pcent%\%}"
    [[ "$dev" =~ ^[0-9]+$ && "$pcent" =~ ^[0-9]{1,3}$ && "$size" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ ]] || continue
    echo "${area}|${dev}|${pcent}|${size}|${avail}"
    found=1
done

if (( found == 0 )); then
    echo "error=no storage area could be measured"
    exit 1
fi
