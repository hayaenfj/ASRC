# Functional conformance and software evidence

`scripts/conformance.sh IMAGE [REPORT.json]` resolves a local image once to its
immutable ID, selects component suites through `profiles/profiles.tsv`, and
emits a JSON result. Each suite runs with a read-only root filesystem, networking
disabled, a read-only probe mount, bounded tmpfs, 2 GiB memory and 256 processes.
Baseline suites run as UID 1000 with no capabilities. Browser adds SYS_CHROOT;
active full runs as UID 0 with only NET_RAW. Suites have 90-second
limits (180 seconds for full), with a five-second forced-termination grace period.
Podman also imposes an independent engine deadline ten seconds above the suite
limit, including when container signal syscalls are denied. A failed suite makes the command fail, while the
remaining suites still run and appear in the report.

```sh
make ENGINE=podman conformance-web
ASRC_ENGINE=podman scripts/conformance.sh asrc:full build/conformance.json
```

Create the report's parent directory first (`mkdir -p build`). Direct
`conformance.sh` invocations default to Podman; use `ASRC_ENGINE=docker` to
select Docker explicitly (not yet verified). Make targets pass their selected
engine. The report is still written on a failed suite, and the script returns
nonzero; inspect both its JSON and stderr. `make check` checks source contracts;
smoke checks runtime flags/identity/command presence; conformance adds the
representative workflows below. A passed earlier stage does not replace a
later stage.

See [probe definitions](../tests/probes/README.md) for exact coverage. These are
representative workflows, not a functional guarantee for every installed tool.
They use generated local fixtures, a loopback HTTP server and a loopback SYN
scan. The fixture server shuts down through a loopback HTTP request, without
requiring permission to signal a child process. Proxy variables are cleared and
stdin processing is disabled for Nuclei. Captured evidence and external targets
are never used. Other tools retain
the existing smoke command-presence checks.

## SBOM generation and scanning

Syft 1.57.2 and Grype 0.122.1 are downloaded as host tools from their official
GitHub releases. The installer checks SHA-256 against the committed
`tools/scanners.sha256`; no downloaded install script is executed. Neither tool
is added to the ASRC runtime. Linux native jobs scan rootful Podman's local
containers-storage directly rather than exporting another full image archive.

```sh
scripts/install-scanners.sh
sudo scripts/scan.sh containers-storage:localhost/asrc:core build/evidence
```

The containers-storage example requires the image to be in the same rootful
Podman store as the scanner process; a rootless or remote VM image is a
different store. Run scanning on that Linux engine host. For a custom scanner
directory, use `scripts/install-scanners.sh DIRECTORY` and set
`ASRC_SCANNER_BIN` to its absolute path when running `scan.sh`. Initial scans
need vulnerability-database network access. A failed scanner/DB operation
fails the command; the absence of a severity gate does not hide such errors.

Outputs include:

| File | Contents |
| --- | --- |
| `sbom.syft.json` | Full Syft software/file catalog; host scanner configuration removed |
| `sbom.full.spdx.json` | Full Syft SPDX 2.3 output |
| `sbom.spdx.json` | Attested package-only SPDX view, retaining every package and package dependency |
| `vulnerabilities.json` | Grype findings and DB provenance; host configuration/cache paths removed |
| `grype-db.json` | DB build, schema and validation status |
| `scan-summary.json` | Scanner versions, observed distribution mapping, counts and coverage warning |
| `scan.sha256` | Hashes of all scan outputs |

The package-only view removes file records and file relationships, removes file
verification codes, and marks packages `filesAnalyzed: false`. Its namespace and
creator identify the derived view. No package, package dependency or license is
discarded. The complete original catalogs remain available in the evidence
archive. This keeps the signed SBOM within GitHub's 16 MiB payload limit without
truncating a file or omitting packages. Oversized output fails publication.

Grype scans the rich Syft JSON. Vulnerability matches do not fail the job; tool,
feed, schema or SBOM-generation errors do. Kali OS matching is **unvalidated**:
the observed core scan maps Kali 2026.3 to Debian 2026.3 and reports zero matches.
That is not evidence that the image is vulnerability-free. Every summary carries
this limitation. Issue automation and automatic fix-version decisions remain
deferred until mapping accuracy is characterized.

## Published evidence

All ten native build/smoke/conformance/scan jobs must succeed. Each child image
digest receives a GitHub SPDX SBOM attestation. Multi-architecture index and
release-set provenance remain in place. The release set binds each architecture's
SBOM hash, vulnerability-report hash and evidence-manifest hash. The manifest in
turn binds identity, package inventory, probe results, logs and scan hashes.

Download `evidence.tar.gz` and `release-set.json` from the same GitHub prerelease.
Follow [the complete verification commands](releases.md#select-and-verify-a-complete-release)
to compare the downloaded JSON with the attested OCI artifact and locate the
selected evidence directory.
Verify the signed release set first, compare the relevant manifest hash, then
run `sha256sum -c evidence.sha256` and `sha256sum -c scan.sha256` in that evidence
directory. Verify a child SBOM attestation using its recorded child digest:

```sh
gh attestation verify oci://ghcr.io/hayaenfj/asrc@sha256:CHILD_DIGEST \
  --repo hayaenfj/ASRC --predicate-type https://spdx.dev/Document
```

These checks establish binding to the published image and scanner execution,
not the absence of vulnerabilities or full coverage of every security workflow.

## Verified publication

The [first SBOM/conformance preview](https://github.com/hayaenfj/ASRC/releases/tag/2026.12.02-322545d-r46857678678a1)
passed all ten native build/smoke/conformance/scan jobs and all ten child SBOM
attestations in the [publication run](https://github.com/hayaenfj/ASRC/actions/runs/46857678678).
Downloaded evidence was checked against the signed release set: both hash
manifests passed, every probe suite passed, Syft and conformance image IDs
matched, and every child SPDX attestation verified. The source CI also passed
[all ten combinations](https://github.com/hayaenfj/ASRC/actions/runs/46857677637).

Full's package-only SPDX is about 7.9 MB, within the attestation limit; the full
118 MB SPDX and rich Syft catalog are retained. The Release body lists Critical
and High match candidates for each architecture. Web reports 28/142 and full
31/151 respectively. These counts are not deduplicated or adjudicated and must
not be interpreted as confirmed exploitable vulnerabilities or dismissed merely
because Kali's OS mapping is uncertain. Most Web Critical/High matches came
from Go modules, with additional Ruby-gem matches. Manual triage is the next
security priority; automated issue creation remains deferred.
