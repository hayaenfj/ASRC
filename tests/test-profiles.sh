#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for profile in core web browser forensics full; do
    components=$(sh scripts/profile.sh "$profile")
    test -n "$components"
    for component in $components; do test -s "profiles/$component.packages"; done
done
test "$(sh scripts/profile.sh full)" = 'core web browser forensics full'
test "$(sh scripts/profile.sh forensics)" = 'core forensics'
if sh scripts/profile.sh invalid >/dev/null 2>&1; then exit 1; fi
# Verify the Dockerfile graph against the contract instead of trusting a second model.
awk -F '\t' 'NR>1 { print $1, $2, $3 }' profiles/profiles.tsv | while read -r profile parent components; do
    if [ "$parent" = - ]; then
        grep -F 'FROM ${KALI_IMAGE} AS core-packages' Dockerfile >/dev/null
    else
        grep -Fx "FROM $parent-packages AS $profile-packages" Dockerfile >/dev/null
    fi
    actual=$(awk -v stage="$profile-packages" '
      $1=="FROM" { active=($NF==stage) }
      active && $1=="COPY" && $2 ~ /^profiles\/.*\.packages$/ {
        gsub(/^profiles\//,"",$2); gsub(/\.packages$/,"",$2)
        printf "%s%s", sep,$2; sep=","
      }
      END { print "" }
    ' Dockerfile)
    test "$actual" = "$components"
done
# Extras must fail before contacting an engine if the tag is absent or canonical.
if ASRC_ENGINE=false sh scripts/build.sh --add amass >/dev/null 2>&1; then exit 1; fi
if ASRC_ENGINE=false sh scripts/build.sh --add amass --tag asrc:web >/dev/null 2>&1; then exit 1; fi
if ASRC_ENGINE=false sh scripts/build.sh --platform linux/unknown >/dev/null 2>&1; then exit 1; fi
if ASRC_ENGINE=false sh scripts/build.sh --add amass --tag asrc:web-amd64 >/dev/null 2>&1; then exit 1; fi

scratch=$(mktemp -d)
trap 'rm -f "$scratch/profiles/profiles.tsv" "$scratch/scripts/profile.sh" "$scratch/engine" "$scratch/args.pull" "$scratch/args.build"; rmdir "$scratch/profiles" "$scratch/scripts" "$scratch"' EXIT HUP INT TERM
mkdir "$scratch/profiles" "$scratch/scripts"
cp scripts/profile.sh "$scratch/scripts/profile.sh"
for mutation in cycle missing duplicate; do
    case "$mutation" in
        cycle) sed 's/core	-	core/core	full	core/' profiles/profiles.tsv ;;
        missing) sed '/^web	/d' profiles/profiles.tsv ;;
        duplicate) sed 's/forensics,full/forensics,web/' profiles/profiles.tsv ;;
    esac > "$scratch/profiles/profiles.tsv"
    if sh "$scratch/scripts/profile.sh" full >/dev/null 2>&1; then
        echo "accepted malformed graph: $mutation" >&2; exit 1
    fi
done

cp tests/mock-engine.sh "$scratch/engine"
chmod 0755 "$scratch/engine"
ASRC_TEST_LOG="$scratch/args" ASRC_ENGINE="$scratch/engine" sh scripts/build.sh --profile core --platform linux/amd64
grep -Fx 'linux/amd64' "$scratch/args.pull" >/dev/null
grep -Fx 'linux/amd64' "$scratch/args.build" >/dev/null
grep -Fx 'asrc:core-amd64' "$scratch/args.build" >/dev/null
ASRC_TEST_LOG="$scratch/args" ASRC_ENGINE="$scratch/engine" sh scripts/build.sh --profile core --platform linux/amd64 --tag example:check
grep -Fx 'example:check' "$scratch/args.build" >/dev/null
