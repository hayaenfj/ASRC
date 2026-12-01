#!/bin/sh
set -eu

profile=core
tag=
extras=
engine="${ASRC_ENGINE:-}"

usage() {
    echo "usage: scripts/build.sh [--profile core|web|browser|forensics|full] [--tag IMAGE] [--add PACKAGE ...]" >&2
    exit 2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --profile)
            [ "$#" -ge 2 ] || usage
            profile="$2"
            shift 2
            ;;
        --tag)
            [ "$#" -ge 2 ] || usage
            tag="$2"
            shift 2
            ;;
        --add)
            [ "$#" -ge 2 ] || usage
            case "$2" in
                ''|[!a-z0-9]*|*[!a-z0-9+.-]*) echo "invalid Kali package: $2" >&2; exit 2 ;;
            esac
            extras="${extras}${extras:+ }$2"
            shift 2
            ;;
        -h|--help) usage ;;
        *) usage ;;
    esac
done

case "$profile" in core|web|browser|forensics|full) ;; *) usage ;; esac
if [ -z "$engine" ]; then
    if command -v docker >/dev/null 2>&1; then engine=docker
    elif command -v podman >/dev/null 2>&1; then engine=podman
    else echo "docker or podman is required" >&2; exit 1
    fi
fi
[ -n "$tag" ] || tag="asrc:$profile"

exec "$engine" build --pull \
    --build-arg "ASRC_PROFILE=$profile" \
    --build-arg "ASRC_EXTRA_PACKAGES=$extras" \
    --tag "$tag" .
