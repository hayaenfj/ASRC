#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
cleanup() {
    for profile in core web browser forensics full; do
        for arch in amd64 arm64; do
            rm -f "$scratch/evidence-$profile-$arch/scan-summary.json"
            rmdir "$scratch/evidence-$profile-$arch"
        done
    done
    rmdir "$scratch"
}
trap cleanup EXIT HUP INT TERM
for profile in core web browser forensics full; do
    for arch in amd64 arm64; do
        mkdir "$scratch/evidence-$profile-$arch"
        jq -n '{findings:[{severity:"Critical",count:2},{severity:"High",count:3}]}' > "$scratch/evidence-$profile-$arch/scan-summary.json"
    done
done
notes=$(sh scripts/release-notes.sh "$scratch")
test "$(printf '%s\n' "$notes" | grep -c ' | 2 | 3 |$')" -eq 10
printf '%s\n' "$notes" | grep -Fq 'not deduplicated or confirmed'
rm "$scratch/evidence-core-amd64/scan-summary.json"
if sh scripts/release-notes.sh "$scratch" >/dev/null 2>&1; then exit 1; fi
