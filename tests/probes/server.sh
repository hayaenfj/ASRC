#!/bin/sh
# Sourced only inside an isolated conformance container.
mkdir -p /work/www
printf 'ASRC-CONFORMANCE\n' > /work/www/index.html
python3 /probes/http-fixture.py >/work/server.log 2>&1 &
server_pid=$!
# Cooperative shutdown also works when the container policy denies kill().
trap 'curl --noproxy "*" --max-time 5 --silent --fail -X POST http://127.0.0.1:8765/__asrc_shutdown >/dev/null 2>&1 || true; wait "$server_pid" 2>/dev/null || true' EXIT HUP INT TERM
attempt=0
until curl --noproxy '*' --max-time 2 --silent --fail http://127.0.0.1:8765/ >/dev/null; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 50 ] || exit 1
    sleep 0.1
done
