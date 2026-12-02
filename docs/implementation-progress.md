# Release architecture implementation

## Increment 1: contract, layered builds, identity and smoke

`profiles/profiles.tsv` is the authoritative graph. Each row gives its parent
and only the additional components; `scripts/profile.sh` derives the complete
ordered closure. `make check` verifies the Dockerfile's parent and component
install sequence against that table. Package lists and profile purposes remain
unchanged. `full` extends `browser` and installs forensics and active packages.

All package stages use one install/hardening helper, including custom extras.
The helper preserves service-start suppression and captures APT index hashes
before cleanup. These are observed rolling inputs, not a frozen repository
snapshot or historical rebuilding guarantee.

Runtime identity records the profile, source revision (with a dirty marker),
contract hash, architecture, extra packages and installed-manifest hash.
This initial identity is not the complete release evidence schema. Smoke pins
the local image ID, checks identity/package consistency, batches command
presence checks and asserts baseline security flags. Functional conformance
and release publication remain subsequent increments.

## Decisions for subsequent release work

Use a unique candidate ID before building, preserve the candidate digest map
for publication retries, and assign a new ID when rebuilding. OCI digests
identify content. Finalize image attestations before generating release-set
evidence; attest the release-set artifact without embedding its own attestation
hash in its payload. The OCI release-set is the completion authority, with the
GitHub Release derived from it. Serialize publication.

Repository comparison must distinguish shared signed InRelease identity from
architecture-specific package indexes. Cache freshness and repository selection
must be specified before enabling release builds. Publish SBOM and vulnerability
reports first; automatic issue lifecycle and rebuild dispatch are deferred until
Kali scanner accuracy is measured. Japanese documentation accompanies the public
release interface. The original design remains Proposed pending these updates.

## Verification (2026-12-02)

- `make check` and `git diff --check`: passed.
- Podman native arm64: all five `build-*` and `smoke-*` targets passed on the final code.
- Custom core build with explicit `--add jq` and its smoke: passed.
- Wrong expected profile: rejected before runtime probes.
- Full contains 920 packages; its package manifest SHA-256 is
  `e6decaf443f265675e5334b66ca4cfc05f353c468934807d78f9480745f3d35a`,
  matching the earlier browser-parent prototype manifest.
- The custom test image tag was removed after verification; standard tags now refer to the new local builds.
- amd64 emulated builds and smoke were subsequently checked; see
  [amd64 verification](amd64-verification.md). Browser/full remain blocked by
  sandbox namespace behavior in the available QEMU environment.
- Native GitHub Actions subsequently passed all ten build/smoke combinations.
  GHCR preview publication, multi-architecture tags and GitHub provenance were
  implemented; see [CI and releases](releases.md).
- Representative functional probes, SBOM attestations and report-only scans were
  subsequently published and verified; see [conformance and scanning](conformance-and-scanning.md).
- Not yet verified: Docker, measured peak-disk/headroom acceptance, full per-tool
  functional coverage, portfolio compressed-size acceptance, Kali vulnerability
  mapping accuracy and the design's complete release schema requirements.
