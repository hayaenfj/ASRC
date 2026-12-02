#!/bin/sh
set -eu

profile=core
tag=
extras=
platform="${ASRC_PLATFORM:-}"
engine="${ASRC_ENGINE:-}"

usage() {
    echo "usage: scripts/build.sh [--profile core|web|browser|forensics|full] [--platform linux/amd64|linux/arm64] [--tag IMAGE] [--add PACKAGE ...]" >&2
    exit 2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --platform)
            [ "$#" -ge 2 ] || usage
            platform="$2"
            shift 2
            ;;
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
case "$platform" in ''|linux/amd64|linux/arm64) ;; *) usage ;; esac
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
sh scripts/profile.sh "$profile" >/dev/null
if [ -n "$extras" ]; then
    [ -n "$tag" ] || { echo '--add requires an explicit custom --tag' >&2; exit 2; }
    case "$tag" in
        asrc:core|asrc:web|asrc:browser|asrc:forensics|asrc:full|asrc:*-amd64|asrc:*-arm64|*:*-20??.??.??-*)
            echo 'custom builds cannot overwrite standard tags' >&2; exit 2 ;;
    esac
fi
contract_hash=$(cat profiles/profiles.tsv profiles/*.packages | shasum -a 256 | cut -d ' ' -f 1)
revision=$(git rev-parse HEAD)
if [ -n "$(git status --porcelain --untracked-files=normal)" ]; then revision="$revision-dirty"; fi
if [ -z "$engine" ]; then
    if command -v docker >/dev/null 2>&1; then engine=docker
    elif command -v podman >/dev/null 2>&1; then engine=podman
    else echo "docker or podman is required" >&2; exit 1
    fi
fi
if [ -z "$tag" ]; then
    tag="asrc:$profile"
    [ -z "$platform" ] || tag="$tag-${platform#linux/}"
fi
if [ -n "$platform" ]; then
    # Explicit platform builds use separate default tags to preserve native images.
    set -- --platform "$platform"
else
    set --
fi

requested_base=${ASRC_KALI_IMAGE:-docker.io/kalilinux/kali-rolling:latest}
case "$requested_base" in
    docker.io/kalilinux/kali-rolling:latest|docker.io/kalilinux/kali-rolling@sha256:*) ;;
    *) echo 'only the official Kali base is allowed' >&2; exit 2 ;;
esac
"$engine" pull "$@" "$requested_base"
base=$("$engine" image inspect --format '{{index .RepoDigests 0}}' "$requested_base")
case "$base" in
    docker.io/kalilinux/kali-rolling@sha256:*) ;;
    *) echo 'cannot resolve the official Kali base digest' >&2; exit 1 ;;
esac

exec "$engine" build --pull \
    "$@" \
    --build-arg "KALI_IMAGE=$base" \
    --build-arg "ASRC_SOURCE_REVISION=$revision" \
    --build-arg "ASRC_CONTRACT_HASH=$contract_hash" \
    --build-arg "ASRC_PROFILE=$profile" \
    --build-arg "ASRC_EXTRA_PACKAGES=$extras" \
    --tag "$tag" .
