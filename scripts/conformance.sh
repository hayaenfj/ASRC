#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
image=${1:-asrc:core}
report=${2:-/dev/stdout}
engine=${ASRC_ENGINE:-podman}
image=$("$engine" image inspect --format '{{.Id}}' "$image")
profile=$("$engine" image inspect --format '{{ index .Config.Labels "io.asrc.profile" }}' "$image")
arch=$("$engine" image inspect --format '{{.Architecture}}' "$image")
case "$arch" in amd64|arm64) ;; *) exit 2 ;; esac
components=$(sh "$root/scripts/profile.sh" "$profile")
printf '{"image_id":"%s","profile":"%s","architecture":"%s","suites":[' "$image" "$profile" "$arch" > "$report"
separator=
failed=0
for component in $components; do
    echo "conformance: running $component" >&2
    set -- --user 1000:1000
    limit=90
    case "$component" in
        browser) set -- "$@" --cap-add SYS_CHROOT ;;
        full) set -- --user 0:0 --cap-add NET_RAW; limit=180 ;;
    esac
    case "${engine##*/}" in
        podman) set -- "$@" --timeout "$((limit + 10))" ;;
    esac
    if "$engine" run --rm --platform "linux/$arch" --read-only --network none \
        --tmpfs /tmp:rw,noexec,nosuid,size=256m --tmpfs /work:rw,noexec,nosuid,size=64m,mode=1777 \
        --cap-drop ALL --security-opt no-new-privileges --pids-limit 256 --memory 2g \
        --env HTTP_PROXY= --env HTTPS_PROXY= --env ALL_PROXY= \
        --env http_proxy= --env https_proxy= --env all_proxy= \
        --env NO_PROXY=127.0.0.1,localhost --env no_proxy=127.0.0.1,localhost \
        "$@" --volume "$root/tests/probes:/probes:ro" --entrypoint timeout "$image" \
        --kill-after=5s "${limit}s" sh "/probes/$component.sh" >&2; then
        status=passed
    else
        status=failed
        failed=1
    fi
    printf '%s{"id":"%s","status":"%s","timeout_seconds":%s}' "$separator" "$component" "$status" "$limit" >> "$report"
    separator=,
done
printf ']}\n' >> "$report"
exit "$failed"
