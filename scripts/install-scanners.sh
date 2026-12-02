#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
destination=${1:-"$root/build/tools"}
mkdir -p "$destination"
destination=$(CDPATH= cd -- "$destination" && pwd)
case "$(uname -s)" in Linux) os=linux ;; Darwin) os=darwin ;; *) exit 2 ;; esac
case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) exit 2 ;; esac
scratch=$(mktemp -d)
trap 'rm -f "$scratch/archive.tar.gz"; rmdir "$scratch"' EXIT HUP INT TERM
for tool in syft grype; do
    case "$tool" in syft) version=1.57.2 ;; grype) version=0.122.1 ;; esac
    archive="${tool}_${version}_${os}_${arch}.tar.gz"
    checksum=$(awk -v file="$archive" '$2 == file {print $1}' "$root/tools/scanners.sha256")
    [ "${#checksum}" -eq 64 ] || { echo "unsupported scanner platform: $archive" >&2; exit 2; }
    curl --fail --silent --show-error --location --retry 3 --max-time 180 \
        "https://github.com/anchore/$tool/releases/download/v$version/$archive" -o "$scratch/archive.tar.gz"
    printf '%s  %s\n' "$checksum" "$scratch/archive.tar.gz" | shasum -a 256 -c -
    tar -xzf "$scratch/archive.tar.gz" -C "$destination" "$tool"
done
