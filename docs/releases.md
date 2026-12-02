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

```sh
gh release list --repo hayaenfj/ASRC
gh release download RELEASE_ID --repo hayaenfj/ASRC --pattern release-set.json
gh attestation verify oci://ghcr.io/hayaenfj/asrc:release-set-RELEASE_ID --repo hayaenfj/ASRC
jq '.profiles[] | select(.profile == "web")' release-set.json
podman pull ghcr.io/hayaenfj/asrc@sha256:DIGEST_FROM_RELEASE_SET
```

Verify provenance for the chosen profile digest as well, using the same
`gh attestation verify` command with its digest reference. A missing or failed
attestation does not establish trusted completion. Retained earlier complete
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
