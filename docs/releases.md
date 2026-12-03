# CI and preview image publication

CI runs `make check` and native build/smoke jobs for all five profiles on
`ubuntu-24.04` and `ubuntu-24.04-arm`. Pull-request CI has read-only repository
permissions and does not log into GHCR. Actions are pinned by full commit SHA.
Each image job uses a fresh runner and reports disk capacity; no automatic
pruning is performed.

The manually dispatched or weekly **Publish images** workflow resolves one official Kali
index digest for the matrix. Each successful native build/smoke pushes a
candidate reference and uploads its identity, package inventory, smoke and
functional-probe results, SBOM, vulnerability report and digest. Only after all
ten jobs and their child SBOM attestations succeed does the publisher create five
multi-architecture profile tags and GitHub provenance attestations. It pushes
and attests an OCI release-set artifact, then creates a GitHub prerelease with
`release-set.json` and the evidence archive.

```sh
gh workflow run release.yml --repo hayaenfj/ASRC
```

The weekly schedule is Monday 03:17 UTC (12:17 JST). Tags have the form
`<profile>-YYYY.MM.DD-<source>-r<run-id>a<attempt>`. There are
no mutable `latest` or `rolling` tags. A rerun gets a new attempt suffix instead
of rebuilding over an earlier tag when rerunning the entire workflow. Candidate
tags and the source tag reserved at preparation are not complete releases.
Select a profile from an attested `release-set-<release-id>` record and pin its
digest. A GitHub prerelease is a human-facing copy of that record.

## Select and verify a complete release

The host needs GitHub CLI (`gh`, with attestation verification available),
[ORAS](https://oras.land/docs/commands/oras_pull/), jq, tar, `shasum` and a
container engine. Authenticate `gh` when required by GitHub's API. Public GHCR
image pulls need no registry login. Run these commands in a fresh verification
directory; set `RELEASE_ID` to a completed prerelease, `PROFILE` to the desired
profile and `ARCH` to `amd64` or `arm64`.

```sh
set -eu
: "${RELEASE_ID:?Select a completed release}" "${PROFILE:?Select a profile}" "${ARCH:?Select amd64 or arm64}"
IMAGE=ghcr.io/hayaenfj/asrc
mkdir -p trusted download
SET_DIGEST=$(oras resolve "$IMAGE:release-set-$RELEASE_ID")
gh attestation verify "oci://$IMAGE@$SET_DIGEST" --repo hayaenfj/ASRC
oras pull "$IMAGE@$SET_DIGEST" --output trusted
gh release download "$RELEASE_ID" --repo hayaenfj/ASRC --dir download \
  --pattern release-set.json --pattern evidence.tar.gz
cmp trusted/release-set.json download/release-set.json
jq -e --arg id "$RELEASE_ID" '.release_id == $id' trusted/release-set.json >/dev/null
PROFILE_DIGEST=$(jq -er --arg p "$PROFILE" '.profiles[] | select(.profile==$p) | .digest' trusted/release-set.json)
CHILD_DIGEST=$(jq -er --arg p "$PROFILE" --arg a "$ARCH" '.profiles[] | select(.profile==$p) | .platforms[$a]' trusted/release-set.json)
gh attestation verify "oci://$IMAGE@$PROFILE_DIGEST" --repo hayaenfj/ASRC
gh attestation verify "oci://$IMAGE@$CHILD_DIGEST" --repo hayaenfj/ASRC \
  --predicate-type https://spdx.dev/Document
podman pull --platform "linux/$ARCH" "$IMAGE@$CHILD_DIGEST"
```

Use `gh release list --repo hayaenfj/ASRC` to find candidate release IDs. Stop
if any command fails. Verifying an OCI attestation alone does not bind an
independently downloaded JSON file: `oras pull` fetches the attested artifact
by immutable digest and `cmp` checks the GitHub copy. The profile digest is a
multi-architecture index; `CHILD_DIGEST` selects exactly one platform. Record
both the release ID and chosen child digest for reruns.

## Verify the downloaded evidence

Continue in the same shell and verification directory. Extract the archive in
an isolated directory, then check its selected manifest against the **trusted**
release set before checking files listed in that manifest:

```sh
tar -xzf download/evidence.tar.gz -C download
DIRECTORY="download/evidence/evidence-$PROFILE-$ARCH"
MANIFEST_SHA=$(jq -er --arg p "$PROFILE" --arg a "$ARCH" '.profiles[] | select(.profile==$p) | .evidence[$a].manifest_sha256' trusted/release-set.json)
printf '%s  %s\n' "$MANIFEST_SHA" "$DIRECTORY/evidence.sha256" | shasum -a 256 -c -
(cd "$DIRECTORY" && shasum -a 256 -c evidence.sha256 && shasum -a 256 -c scan.sha256)
jq -e --arg p "$PROFILE" --arg a "$ARCH" '.profile==$p and .architecture==$a' "$DIRECTORY/identity.json" >/dev/null
jq -e '.suites | length>0 and all(.status=="passed")' "$DIRECTORY/conformance.json" >/dev/null
```

Repeat for every profile/platform you consume. An archive's internal hash list
alone is not a trusted binding. Scan results establish observed findings and
coverage limits, not a vulnerability-free image. See
[the evidence file descriptions](conformance-and-scanning.md#sbom-generation-and-scanning).

## Recovery and current limits

A missing or failed attestation does not establish trusted completion.
Retained earlier complete
sets can be selected by digest for rollback; no tags are moved. No automated
registry deletion is configured, and indefinite retention is not guaranteed.
The final GitHub Release job consumes a retained payload artifact and can be
retried independently after a failure. A failure before publication completion
requires a new full-workflow run; existing profile tags are never overwritten.

This publication is a development preview. It includes representative functional
conformance, package SBOM attestations and report-only vulnerability scans; see
[coverage and limitations](conformance-and-scanning.md). It does not yet provide
vulnerability issue automation, signed repository snapshot equality, full
per-tool functional coverage or the design's complete schema validation.
Captured APT evidence describes observed rolling inputs; it does
not guarantee historical rebuilds. The first native image set was published and
verified before enabling the weekly schedule. The package must be public in
GHCR for anonymous pulls; that is verified separately after first publication.
