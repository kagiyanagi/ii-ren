#!/bin/sh
# Set how full the firmware charges the battery; services/Battery.qml runs it through pkexec.
# set-charge-limit.sh TYPE END START TYPES PERCENT
#   TYPE   plain | bool80 | last: how END takes a limit (Battery.qml's chargeLimitCandidates)
#   START  the "charge again below" node, TYPES the kernel's charge_types; "" where there is none
#   PERCENT 50-100, 100 for no limit
set -eu
type=$1 end=$2 start=$3 types=$4 percent=$5

case $percent in '' | *[!0-9]*) exit 2 ;; esac
if [ "$percent" -lt 50 ] || [ "$percent" -gt 100 ]; then exit 2; fi
for node in "$end" "$start" "$types"; do
    case $node in
    *..*) exit 2 ;;
    '' | /sys/class/power_supply/* | /sys/devices/platform/*) ;;
    *) exit 2 ;;
    esac
done

below=$((percent - 5))
[ "$percent" -lt 100 ] || below=0

# Refused where the firmware's own bounds say no, which costs nothing: END decides.
write_start() {
    [ -z "$start" ] || printf '%s' "$below" 2>/dev/null >"$start" || :
}

case $type in
plain)
    # START must stay under END at every moment, so it goes first going down and last going up.
    write_start
    printf '%s' "$percent" >"$end"
    write_start
    ;;
bool80) if [ "$percent" -lt 100 ]; then printf 1; else printf 0; fi >"$end" ;;
last) printf '%s %s' "$below" "$percent" >"$end" ;;
*) exit 2 ;;
esac

# Where the firmware has charge modes (Dell), it keeps to the limit in Custom only.
if [ -n "$types" ] && grep -q Custom "$types"; then
    if [ "$percent" -lt 100 ]; then
        printf Custom >"$types"
    elif grep -q Adaptive "$types"; then
        printf Adaptive >"$types"
    else
        printf Standard >"$types"
    fi
fi
