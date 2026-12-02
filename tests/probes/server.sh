#!/bin/sh
# Sourced only inside an isolated conformance container.
mkdir -p /work/www
printf 'ASRC-CONFORMANCE\n' > /work/www/index.html
python3 -m http.server 8765 --bind 127.0.0.1 --directory /work/www >/work/server.log 2>&1 &
server_pid=$!
trap 'kill -KILL "$server_pid" 2>/dev/null || true; wait "$server_pid" 2>/dev/null || true' EXIT HUP INT TERM
attempt=0
until curl --noproxy '*' --max-time 2 --silent --fail http://127.0.0.1:8765/ >/dev/null; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 50 ] || exit 1
    sleep 0.1
done
