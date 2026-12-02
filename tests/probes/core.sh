#!/bin/sh
set -eu
printf '%s\n' '{"marker":"ASRC-CONFORMANCE","count":7}' > /work/input.json
test "$(jq -r '.count + 1' /work/input.json)" = 8
rg -q ASRC-CONFORMANCE /work/input.json
git -c init.defaultBranch=main init -q /work/repository
git -C /work/repository rev-parse --is-inside-work-tree | grep -qx true
python3 -c 'import hashlib; assert hashlib.sha256(b"ASRC").hexdigest() == "35c978f71196c5deebd11f9e2e8377b01aa134bf19c6d76e33e1bb925b50849a"'
