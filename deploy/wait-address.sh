#!/bin/sh
set -eu
interface=$1
address=$2
attempt=0
while [ "$attempt" -lt 30 ]; do
    if [ -n "$(ip -o address show dev "$interface" to "$address" 2>/dev/null)" ]; then
        exit 0
    fi
    attempt=$((attempt + 1))
    sleep 1
done
echo "Gateway bind address is not ready" >&2
exit 1
