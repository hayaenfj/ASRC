# ASRC Release Architecture and Capability Contract

* **Author:** hayaenfj
* **Status:** Proposed
* **Date:** 2026-12-02

Implementation is proceeding in reviewed increments. The current scope and
superseding release decisions are recorded in [Implementation progress](../implementation-progress.md).
This proposal is not yet an implemented release contract.

--------------------------------------------------------------------------------

## Overview

ASRC provides five Kali-based OCI images for agent-run security work: `core`,
`web`, `browser`, `forensics`, and `full`. The five profile purposes and their
least-capability boundaries remain unchanged. This design improves how those
profiles are defined, built, identified, verified, and released.

The work is driven by measured build and verification behavior rather than a
standalone image-size target. The current arm64 images range from about 370 MB
for `core` to 6.12 GB for `full`. A clean rebuild of `full` took about 443
seconds, while a browser rebuild failed when the shared Podman store had only
1.8 GB free. A stale `full` tag also represented an older profile definition
and failed the current smoke test. These events show that release identity,
build reuse, diagnostics, and verification depth are part of the quality
problem alongside storage.

The intended result is still a small runtime concept: five immutable image
packages, a generic entrypoint, official signed Kali packages, non-root
defaults, and explicit narrow capability exceptions. Additional complexity
belongs in the build, verification, and release process rather than in runtime
services or an embedded orchestrator.

## The Problem

ASRC currently has no single contract that connects a profile's purpose,
requested packages, expected commands, runtime requirements, and verified
workflows. Those facts are repeated across the README, package files,
Dockerfile logic, and smoke script. A change can therefore update one view
without updating the others.

Build and release identity is also ambiguous. Builds start from
`kali-rolling:latest`, update the package index during the build, and install
unlocked package names. The resulting image records installed package names
and versions, but it does not identify the ASRC revision, resolved Kali base,
repository state, explicit package intent, custom extras, or verification
result. A mutable profile tag can therefore name a plausible but stale image.

The logical profile hierarchy is not represented in the OCI package layers.
Every profile installs its complete package union in one separate layer, so
`web` does not reuse the installed `core` layer and `browser` does not reuse
the installed `web` layer. This repeats build work and portfolio storage even
though the profiles are explicitly additive.

Current smoke tests mostly prove that executable paths exist. Across the five
profiles they start about 133 containers, often one per `command -v`, while
providing little evidence that scanner data, browser behavior, forensic
parsers, or active network paths work. Failures are difficult to diagnose and
are not bound to an immutable release identity.

Finally, package removal cannot be judged from byte counts alone. Much of the
`full` image is its intended offline capability, including SecLists,
Metasploit, and ExploitDB. Other content, such as `npm` or general package
documentation, may be removable, but ASRC does not yet have capability tests
that can prove such a change is safe.

## Goals

* Define exactly five public profiles in one versioned contract that connects
  profile purpose, component inheritance, direct package intent, named
  capabilities, runtime requirements, and verification suites.
* Make every released image traceable to the ASRC source revision, profile
  contract, architecture, resolved Kali base, signed repository evidence,
  requested packages, resolved package closure, custom extras, and test result.
* Treat each weekly build as a traceable rolling snapshot. Record the resolved
  base, signed repository metadata, requested packages, installed package
  closure, source revision, and final image digests. Do not claim that an old
  release can be rebuilt after its packages disappear from Kali rolling.
* Reject stale or mismatched images before behavioral smoke checks by testing
  immutable image IDs or digests against the expected release identity.
* Verify every required investigative capability with a small local functional
  probe or a reviewed presence-only exception. Tests must not contact external
  targets.
* Verify the runtime safety contract, including non-root defaults, read-only
  behavior, `NoNewPrivs`, exact capability masks, absence of setid bits and
  retained file capabilities, and profile-specific negative boundaries.
* Reduce unique compressed storage for the clean five-profile portfolio by at
  least 20%, with 25% as the working target, without silently removing required
  capability. Measure standalone image size separately from portfolio reuse.
* Ensure metadata-only and runtime-script changes do not rerun package-install
  stages. Package changes should rebuild only the affected profile lineage.
* Publish all required profiles and architectures as one verified release set.
  Do not create the authoritative GitHub Release until all ten profile/platform
  results and all five multi-architecture tags pass final verification.
  Rollback selects a retained earlier digest set without rebuilding.
* Replace late low-space failures with a non-destructive preflight that reports
  selected engine details, available storage, expected headroom, and safe
  operator-controlled recovery guidance.
* Evaluate package and file removals through explicit capability decisions,
  measured size changes, and passing workflow tests. Preserve readable license
  evidence for every installed package.

## Non-Goals

* Changing the purposes of the five profiles or adding more public profiles.
* Making `full` small by silently removing or externalizing required tools,
  wordlists, exploit data, or forensic capability.
* Turning ASRC into an orchestrator, authorization service, target policy
  engine, evidence store, scheduler, or embedded agent host.
* Enforcing caller-owned network, mount, resource, credential, target-scope,
  or evidence-retention policy from inside the image.
* Adding a desktop, SSH server, systemd service, sudo workflow, embedded
  credential, privileged-container dependency, or container-engine socket.
* Installing packages in a running inspection container.
* Replacing official signed Kali packages with hand-extracted binaries,
  unsigned mirrors, or locally repackaged dependencies.
* Automatically pruning images, tags, containers, volumes, or build caches.
* Claiming byte-for-byte OCI reproducibility until repeated clean builds prove
  equal digests and document any upstream nondeterminism.
* Rebuilding historical releases after their package archives disappear, or
  adding packages to historical releases. Custom builds target the current
  rolling release only.
* Treating apparent image size, package count, or command count as the sole
  measure of quality or capability density.
* Building runtime telemetry, distributed tracing, or engagement logging into
  the images. Runtime command and evidence telemetry remains the caller's
  responsibility.

## Open Questions

These questions require measurement rather than another architecture choice:

* Can the `full` build, SBOM scan, and conformance suite fit within the 14 GB
  storage available on standard public GitHub-hosted amd64 and arm64 runners?
* What false-positive and false-negative patterns does Grype produce when it
  maps Kali packages to Debian vulnerability data through `ID_LIKE`?
* How much unique compressed blob storage and pull transfer does the staged OCI
  graph save in GHCR compared with the current monolithic profile layers?

Failure to meet a measurement target does not authorize silent capability
removal. It sends the affected stage back for a smaller implementation or an
explicit design revision.

## Critical User Journeys

### CUJ 1: Run a published profile

* **Given**: A user chooses one ASRC profile and a published immutable release.
* **When**: The user pulls `ghcr.io/<owner>/asrc:<profile>-<release-id>` or the
  corresponding digest and starts it with the documented runtime contract.
* **Then**: The selected architecture is resolved automatically, the image
  identifies its source and package closure, and the profile runs without
  runtime package installation or an ASRC service.

### CUJ 2: Re-run an earlier investigation environment

* **Given**: A report records the image digest used for an investigation.
* **When**: The user pulls and runs that digest later.
* **Then**: The same immutable image content is used. ASRC does not rebuild the
  image from a later Kali repository or move a `latest` or `rolling` tag.

### CUJ 3: Build a current custom variant

* **Given**: A user needs an additional official Kali package that is not in a
  standard profile.
* **When**: The user invokes the validated builder with `--add PACKAGE` and an
  explicit custom tag, or writes a user-owned derived Dockerfile.
* **Then**: The package is installed during image build, the resolved closure
  and explicit extra are recorded, hardening is rerun, and the standard
  profile tag is not overwritten. Vendor or locally built `.deb` files remain
  outside the ASRC-validated guarantee.

### CUJ 4: Publish the weekly rolling snapshot

* **Given**: The scheduled public GitHub Actions workflow starts from one ASRC
  commit and one resolved Kali base index.
* **When**: Native amd64 and arm64 jobs build and verify all five profiles.
* **Then**: A release is published only after all ten platform/profile results
  pass. GHCR receives immutable profile tags, GitHub receives the complete
  digest set, and each digest receives provenance and SBOM attestations.

### CUJ 5: Respond to a vulnerability finding

* **Given**: Grype reports a Critical or High finding from the Syft SBOM.
* **When**: CI checks whether an updated official Kali rolling package is
  available.
* **Then**: CI opens or updates a GitHub Issue. If a fixed package is available,
  an emergency rebuild and rescan runs immediately. If no fix exists, the
  report remains visible and the workflow does not inject an external package
  or modify an existing image.

## Technical Plan (Architecture)

### System boundaries

The design keeps four responsibilities separate:

* **Image**: installed contents, default UID, filesystem hardening, generic
  entrypoint, profile identity, and package inventory.
* **Builder**: contract validation, official Kali package resolution, staged
  image construction, custom extras, hardening, and build evidence.
* **GitHub release workflow**: native architecture builds, verification,
  immutable publication, SBOM, attestations, vulnerability reports, the OCI
  release-set artifact, and the matching GitHub Release.
* **Caller**: authorization, target scope, credentials, network policy, mounts,
  capabilities, resource limits, command history, and evidence retention.

The runtime image does not gain a daemon, embedded agent, authorization check,
or package installer workflow.

### Profile and capability contract

Keep the existing package-list files and add small tab-separated contract
tables under `profiles/`. Tabs are field separators; field values cannot
contain tabs or newlines. IDs use lowercase ASCII letters, digits, and hyphens.

* `profiles/components.tsv` maps each component ID to its package-list file,
  purpose, and risk tier. Components are `core`, `web`, `browser`, `forensics`,
  and `active-validation`.
* `profiles/profiles.tsv` defines exactly five public profile IDs, their OCI
  parent, ordered components, runtime mode, and conformance suites.
* `profiles/capabilities.tsv` maps a capability ID to its owning component,
  direct Kali package, expected commands or data, and probe ID.
* `profiles/runtime.tsv` defines the default UID, allowed capability additions,
  writable paths, temporary-space contract, and network assumptions for each
  runtime mode.

A POSIX shell and `awk` validator rejects malformed rows, unknown IDs,
duplicates, cycles, unreachable components, a profile count other than five,
missing package files, capabilities without owners, and commands without a
probe or an explicit presence-only exception. The package lists remain simple
one-package-per-line files consumed by APT. README profile tables and smoke
selection are checked against the TSV contract rather than maintained as
independent profile models.

### OCI build graph

The Dockerfile uses named targets that mirror the selected product graph:

```text
official Kali rolling index digest
└── core
    ├── web
    │   └── browser
    │       └── full
    │           ├── add forensics packages
    │           └── add active-validation packages
    └── forensics
```

The parent choice was measured with two complete arm64 prototypes built from
the same `core` image and direct package intent. Both produced 920-package
`full` manifests with the same SHA-256 and passed the current smoke suite. The
browser-parent five-profile OCI layout contained 2,344,608,868 unique
compressed blob bytes; the forensics-parent layout contained 2,740,554,833.
The browser parent therefore saved 395,945,965 bytes, or 14.4% of the
forensics-parent portfolio. Their standalone compressed `full` transfers
differed by less than 0.01%, showing that the result comes from portfolio layer
reuse rather than a smaller final filesystem.

The current monolithic portfolio measured 3,348,099,713 compressed blob bytes,
making the browser-parent prototype about 30.0% smaller. That comparison is
directional because rolling package versions were not fully locked between the
old and new builds; the implementation must repeat it with identical signed
repository evidence before accepting the 20% goal. `full` cannot reuse both
independent branches, and ASRC does not merge root filesystems or dpkg databases
with `COPY --from`.

Each package-adding target performs these operations in one layer:

1. Read only the package file for the component being added.
2. Update from the official Kali repository state selected for that build.
3. Install with `--no-install-recommends`.
4. Clean APT lists and package archives.
5. Remove setuid/setgid bits and file capabilities again.
6. Regenerate the installed package inventory and component evidence.

Runtime scripts and release labels are copied after package installation so an
entrypoint, documentation, or label-only change does not invalidate APT
layers. Final public targets set UID/GID 1000, `/work`, the temporary home and
XDG paths, the generic entrypoint, and the final profile identity.

The local builder selects the named target. A standard build may use the normal
profile tag. A build with `--add` requires an explicit noncanonical tag, adds
the requested official Kali packages in a final derived layer, reruns
hardening and inventory, and marks the image as a custom variant. Historical
release customization is not guaranteed. Installing packages in a running
container remains unsupported.

### Build identity and evidence

The workflow resolves the Kali multi-platform index once before the build
matrix and records its digest. Each native architecture job uses the matching
platform manifest and captures the hash of the signed `InRelease` and package
indexes used by APT. If matrix jobs observe different repository metadata, the
release aggregation fails and a later run starts from a new coherent state.

Every image contains versioned, nonsecret identity data with:

* ASRC source revision and clean/dirty state;
* profile-contract hash and profile ID;
* standard or custom variant state and explicit extras;
* architecture and resolved Kali base digest;
* signed repository metadata hashes;
* requested-package hash and installed-package-manifest hash;
* hardening-policy version and build-set candidate ID.

Standard OCI `source`, `revision`, `version`, and `created` fields identify
ASRC. Explicit `io.asrc.base.*` fields identify Kali. The final registry digest
is not embedded in the image because it would be self-referential.

The workflow also generates one canonical `release-set.json`. It records the
release ID, source revision, contract hash, package-closure hash, resolved Kali
index digest, and the five multi-architecture profile digests. For each profile
it also records the amd64 and arm64 child digests plus hashes of its SBOM,
package manifest, test report, and vulnerability report. Keys and profile rows
are sorted before hashing so a retry produces the same blob from the same
verified inputs.

`packages.tsv` remains a compatible two-column package/version inventory.
Richer identity is stored separately. `asrc-info` keeps its current short
default line and adds `--json`, which emits the in-image identity and clearly
states that the external OCI digest is authoritative. It does not embed the
final release ID. The external release-set maps that ID to the verified image
digests after all architectures and profiles are complete.

### Verification tiers

Verification is split into four tiers:

1. **Contract checks** validate shell syntax, TSV schemas and graph, package
   syntax, documentation references, and forbidden explicit content.
2. **Fast smoke** resolves an image once to an immutable ID, validates its
   expected identity, and batches all command checks in one constrained
   container. It reports every missing capability in one result.
3. **Functional conformance** runs small local fixtures for core primitives,
   a loopback web target, local browser HTML and JavaScript, read-only forensic
   samples, local exploit-data lookup, database-free Metasploit startup, and a
   bounded raw-packet probe in an isolated test network.
4. **Release checks** verify native amd64 and arm64 results, package evidence,
   SBOM and attestations, unique blob and image sizes, peak disk, copyright
   files, and the complete release-set record.

All runtime probes use synthetic local inputs. Baseline probes share the
documented read-only, non-root, dropped-capability invocation. Browser and
active-full probes add only their declared exceptions. Safety checks assert
exact effective and bounding capability masks, `NoNewPrivs`, intended writable
paths, no setuid/setgid files, no retained file capabilities, and no forbidden
ports, services, packages, or image configuration.

### GitHub Actions release flow

The public repository uses GitHub-hosted native runners:

* amd64: `ubuntu-24.04`;
* arm64: `ubuntu-24.04-arm`.

A scheduled weekly workflow and a manual emergency trigger perform this flow:

```text
resolve source and Kali base
        │
        ▼
build 5 profiles × 2 native architectures
        │
        ├── contract + smoke + conformance
        ├── package and size evidence
        ├── Syft SPDX JSON SBOM
        └── Grype JSON report
        │
        ▼
verify all 10 results and repository metadata hashes
        │
        ▼
compute release-set package-closure hash
        │
        ▼
publish or verify 5 multi-architecture immutable tags
        │
        ├── GitHub provenance attestation
        ├── GitHub SBOM attestation
        └── verify release-set.json against registry digests
                    │
                    ▼
        publish the tagged OCI release-set artifact
                    │
                    ▼
        publish the matching GitHub Release
```

Candidate architecture manifests use workflow-scoped references and are not
documented as releases. The final release ID is
`YYYY.MM.DD-<short-source-sha>-p<short-release-package-hash>`. The package hash
is computed over a canonical sorted list of all profile, architecture, direct
package, and resolved package-manifest hashes. All five final profile tags use
the same release ID, for example:

```text
ghcr.io/<owner>/asrc:core-2026.12.02-280e477-p7a31c2f
ghcr.io/<owner>/asrc:full-2026.12.02-280e477-p7a31c2f
ghcr.io/<owner>/asrc:release-set-2026.12.02-280e477-p7a31c2f
```

There is no `latest`, `rolling`, or other mutable channel tag. Publication is
idempotent: if a target tag already exists with the expected digest, the
workflow accepts it; if it resolves to another digest, the workflow stops.
This allows a failed publication to resume without moving an immutable tag.

The release-set object is a non-runnable OCI 1.1 artifact with artifact type
`application/vnd.asrc.release-set.v1+json`. Its single content layer is the
canonical `release-set.json`. GHCR documents support for OCI specifications,
and OCI 1.1 defines this image-manifest artifact pattern. The workflow pushes
the artifact only after all five profile tags, digest checks, SBOMs, and
attestations succeed. Its immutable `release-set-<release-id>` tag is the
registry completion marker. A matching GitHub Release is the human-facing
index and carries the same JSON and reports.

Partially published profile tags are not a release when the release-set marker
or matching GitHub Release is absent. A retry either completes the same set by
accepting exact digest matches or stops on any conflict. Users pin a profile's
immutable tag or digest after confirming it appears in the release-set JSON.
Rollback means selecting an earlier complete release set and its retained
digests; no registry tag is moved and no image is rebuilt.

GitHub Artifact Attestations are the only signing mechanism. The workflow uses
OIDC and `actions/attest` to attach build provenance and the Syft SPDX JSON SBOM
to each released digest. ASRC does not maintain a Cosign key pair or a second
signature path.

### Vulnerability reporting and emergency rebuilds

Grype consumes the Syft SBOM and emits a versioned JSON report. The report is
attached to the GitHub Release and records the Grype version, database build,
scan time, detected distribution mapping, and image digest. Because Kali has no
dedicated Grype feed, findings do not block publication.

CI opens or updates one GitHub Issue per normalized vulnerability and affected
release/profile set. A Critical or High finding with an available fixed version
in official Kali rolling triggers the emergency workflow. That workflow starts
from a fresh Kali repository state, rebuilds all five profiles on both native
architectures, rescans them, and publishes a new immutable release only if the
complete matrix passes. It never edits an existing image or installs an
external package. Findings without an official fix remain visible and are
rechecked by later runs.

### Documentation and user interface changes

The English README remains the primary project overview and links to a new
complete Japanese translation at `README.ja.md`. Both documents show:

* the five profiles and their capability boundaries;
* immutable GHCR pull examples;
* digest pinning for reports and repeat execution;
* standard, browser, forensics, and active-full runtime contracts;
* current-release custom builds with `--add`;
* user-owned derived Dockerfiles for unsupported vendor or local `.deb` files;
* the difference between traceable rolling releases and rebuild guarantees;
* SBOM, attestation, vulnerability-report, and GitHub Release verification;
* release-set verification and the rule that profile tags without the matching
  release-set marker are incomplete;
* the absence of runtime package installation and mutable channel tags.

The public CLI changes are limited to:

* `scripts/build.sh --add PACKAGE` requiring `--tag` and producing a custom
  variant identity;
* `scripts/build.sh` selecting a named Dockerfile profile target;
* `scripts/smoke.sh` accepting an expected profile and contract hash and
  reporting all failed capability IDs;
* `asrc-info --json` exposing nonsecret in-image identity;
* new Make targets for contract validation, conformance, evidence measurement,
  and the full local matrix.

### Non-functional requirements

* Standard runtime images remain non-interactive, non-root, immutable by
  contract, and independent of GitHub or GHCR after pull.
* Only official Kali images and signed Kali repository packages enter standard
  or validated custom images.
* Release jobs expose no credentials, tokens, target data, absolute host paths,
  usernames, or environment dumps in image metadata or published evidence.
* GitHub Actions and third-party actions are pinned to immutable commit SHAs;
  tool versions for Syft and Grype are recorded in release evidence.
* A release job performs no automatic cache, image, container, or volume
  pruning. Each fresh hosted runner runs a read-only storage preflight and
  fails before package installation if measured headroom is insufficient.
* The standard public runners' 14 GB storage limit is an acceptance gate. The
  design must reduce build peak or revise the runner decision if `full` cannot
  fit; it must not remove capability or hide the failure.
* Published evidence preserves every `/usr/share/doc/*/copyright` file and
  verifies that each installed package has readable license evidence.

--------------------------------------------------------------------------------

## Alternatives Considered

### Keep each profile as one monolithic package-install layer

This would make identity and test improvements without changing the current
Dockerfile graph. It has the smallest structural migration, but it repeats the
complete package union for each profile, invalidates more build work after a
package change, and cannot meet the portfolio-reuse goal unless registry
compression happens to hide the duplication.

**Rejected by author:** Use the staged graph and retain this as the measured
fallback only if the graph does not preserve package and capability behavior.

### Make `full` inherit from standalone `forensics`

This produces the same installed package manifest and a standalone `full` pull
within 0.01% of the browser-parent result. It shares the smaller forensics
branch, however, and repeats the web and browser lineage inside `full`. The
measured five-profile OCI layout was 395,945,965 compressed bytes larger.

**Rejected by author:** Build `full` from `browser`, then install the forensics
and active-validation components in its own lineage. Repeat the comparison
under locked measurement inputs as an implementation acceptance check.

### Force all profiles into one linear chain

This maximizes superficial layer sharing by making forensics inherit web and
browser content. It also enlarges the forensics pull, adds unrelated attack
surface, and violates the purpose of the independent offline-analysis profile.

**Rejected by author:** Keep `core -> forensics` independent from
`core -> web -> browser -> full`.

### Merge independently built root filesystems or squash final images

Copying a forensics root filesystem into a browser image would require ASRC to
reconcile dpkg state, file conflicts, triggers, ownership, whiteouts, and
license evidence. Squashing avoids that merge but destroys cross-profile blob
sharing, cache reuse, update deltas, and useful build provenance.

**Rejected by author:** Use normal APT operations in a single inheritance
lineage and preserve OCI layers.

### Publish only `full` or externalize its large data sets

Publishing only `full` removes least-capability selection. Externalizing
SecLists, ExploitDB, or Metasploit data reduces the image size but adds runtime
assembly, writable storage, version pairing, and an orchestrator dependency.
Expanding compressed data at first run has the same problems while OCI already
compresses transferred layers.

**Rejected by author:** Keep all five profiles and keep standard `full`
self-contained.

### Remove packages or transitive files before capability tests exist

The package simulation identifies npm as a possible reduction, and broad
documentation or locale removal can reduce bytes. Neither result proves that
browser workflows, offline help, dpkg integrity, or copyright requirements
survive. Manual deletion of package-owned data also makes later upgrades
fragile.

**Rejected by author:** Treat removal as a later capability-density experiment
with local fixtures and measured compressed savings. Evaluate npm and Node.js
separately.

### Use a single YAML or JSON profile specification

A single nested file can express the full graph in one document, but it would
add a parser dependency or require custom parsing in the base build path. It
also mixes package intent, runtime policy, and probe mappings into a larger
change surface.

**Rejected by author:** Keep package lists and use several normalized TSV files
that POSIX shell and `awk` can validate without a new runtime dependency.

### Install additional packages in a running container

Runtime APT is familiar to workstation users, but it makes investigations
mutable, loses a durable package manifest and digest, requires writable system
paths and often root, and cannot be reproduced from a later rolling repository.

**Rejected by author:** Add official Kali packages only in a derived image
build. Keep vendor and locally built `.deb` inputs in user-owned derived
Dockerfiles outside the ASRC validation guarantee.

### Retain package archives to rebuild historical releases

Archiving every `.deb`, signed index, and base needed for future reconstruction
would provide a stronger historical rebuild claim. It would also make ASRC a
long-term package archive, add storage and retention policy, and duplicate a
large part of Kali distribution infrastructure.

**Rejected by author:** Publish traceable rolling snapshots, retain immutable
OCI images and evidence, and make no promise that an old release can be rebuilt
or customized after its packages disappear.

### Publish mutable `latest` or `rolling` tags

Mutable tags shorten pull commands and give users an automatic update channel.
They also make a command change meaning over time, weaken production and audit
records, and recreate the stale-tag ambiguity observed during the baseline
build.

**Rejected by author:** Publish only immutable release tags and digests. Users
select a new release explicitly.

### Use only a GitHub Release as the five-profile completion marker

A GitHub Release can list all profile digests, but registry consumers cannot
verify set completion using GHCR alone. Five registry tag writes are not one
atomic operation, and an interrupted publication can leave a visible subset.
Issuing a new attempt ID after each failure would avoid tag reuse but would
leave abandoned tags and make identity depend on workflow attempts.

**Rejected by author:** Publish a canonical OCI release-set artifact after all
five exact digests and their evidence pass, then publish a matching GitHub
Release. Accept existing tags only when their digests match the candidate.

### Publish to Docker Hub, or publish to both Docker Hub and GHCR

Docker Hub gives another familiar discovery path, and dual publication adds
registry redundancy. It also doubles credentials, promotion logic,
attestations, retention behavior, documentation, and partial-failure states.

**Rejected by author:** Publish the single public release path in one GHCR
repository, with the profile encoded in each tag.

### Use Cosign as a second signature path

Cosign supports registry-native signatures and can work outside GitHub. Running
it beside GitHub Artifact Attestations would create two trust instructions and
two failure paths. Keyless Cosign would still depend on an identity policy that
the project must document and maintain.

**Rejected by author:** Use GitHub Artifact Attestations with OIDC as the only
provenance and SBOM attestation mechanism for the GitHub-hosted release.

### Put the release logic in a portable local script

A portable script could run in other CI providers and make local release
simulation easier. It would also duplicate GitHub-specific permissions, OIDC,
attestation, release, and issue behavior behind an abstraction that ASRC does
not currently need.

**Rejected by author:** Keep build and verification helpers locally runnable,
but implement publication orchestration in GitHub Actions for the public
repository.

### Emulate arm64 on amd64 runners

QEMU would use one runner type and simplify matrix capacity. It adds emulator
behavior to browser, packet, and forensic tests, makes the largest build slower,
and gives weaker runtime evidence for an architecture claimed as supported.

**Rejected by author:** Require native `ubuntu-24.04` and
`ubuntu-24.04-arm` jobs for every profile. Revisit the runner choice rather than
silently dropping a platform if the 14 GB storage measurement fails.

### Block publication on every Grype Critical or High result

A strict gate appears safer, but Grype has no dedicated Kali vulnerability
feed and may infer Debian matches through distribution metadata. Blocking every
inferred finding can permanently stop rolling releases without proving the
Kali package is vulnerable or that a Kali fix exists. Disabling scanning would
hide the same uncertainty.

**Rejected by author:** Publish versioned non-blocking reports, maintain GitHub
Issues, and trigger an emergency full-set rebuild when official Kali rolling
offers a fixed package for a Critical or High finding.

--------------------------------------------------------------------------------

### Additional Resources

* Repository guidance and current implementation: `AGENTS.md`, `README.md`,
  `Dockerfile`, `Makefile`, `profiles/*.packages`, and `scripts/*.sh`.
* OCI artifact format: [OCI Image Manifest Specification](https://github.com/opencontainers/image-spec/blob/main/manifest.md)
  and [OCI Image and Distribution Specifications 1.1](https://opencontainers.org/posts/blog/2024-03-13-image-and-distribution-1-1/).
* Registry behavior: [Working with the GitHub Container registry](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry).
* Attestation behavior: [Using artifact attestations to establish provenance](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations).
* Workflow dispatch permissions: [REST API endpoints for workflows](https://docs.github.com/en/rest/actions/workflows)
  and [GITHUB_TOKEN behavior](https://docs.github.com/en/actions/concepts/security/github_token).
* Local arm64 parent comparison on 2026-12-02: two complete scratch graphs from
  the same `core` image and direct package intent, exported as separate
  five-image OCI layouts and counted by unique compressed blob bytes. Both
  final package manifests and all current smoke checks matched.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Implementation order and stop conditions

Implement this design in six ordered changes. Do not combine package removal
experiments with this work; the standard direct package lists remain unchanged
except for renaming `full.packages` to match its component name.

1. Add the contract tables, schemas, validator, and contract tests. Keep the
   existing Dockerfile behavior until `make check` proves that the current five
   profiles are represented without capability loss.
2. Restructure the Dockerfile into package stages and final public targets. Add
   identity, repository evidence, custom-variant handling, and storage
   preflight. Build all five native-host images before changing CI.
3. Replace command-by-command smoke containers with identity-aware batched
   smoke and functional conformance. Run the same safety checks against all
   profiles and profile-specific fixtures against the owning profiles.
4. Measure the selected browser-parent graph and the old graph with identical
   source, Kali base, signed repository state, architecture, and package intent.
   Confirm the earlier forensics-parent result with the same evidence before
   deleting the comparison target. Stop if installed manifests differ, a
   capability or safety probe fails, or unique compressed portfolio storage
   improves by less than 20%. Do not remove a package to make the graph pass.
5. Add GitHub checks and run the release workflow manually on native amd64 and
   arm64 runners without creating final release tags. Record peak disk for each
   job. Stop and revise the runner design if `full`, its SBOM, and its tests do
   not fit; do not add automatic cleanup or drop capability.
6. Enable the weekly trigger only after the dry run passes. Publish the first
   release set manually, verify it from a clean client, simulate an interrupted
   five-tag publication, resume it by exact digest, and verify rollback by
   selecting an earlier complete set without rebuilding.

Any stop condition leaves the last complete release untouched. It produces a
bounded report under `build/` and requires a design revision or package-owner
decision rather than silently relaxing a contract.

### Contract and artifact formats

All TSV files have one header row, tab separators, UTF-8 text, LF endings, and
no quoting. A field uses comma-separated IDs where a list is needed and `-` for
an empty value. IDs match `^[a-z0-9][a-z0-9-]*$`. Package names retain the
stricter existing Kali package pattern.

The version-1 tables have these columns:

* `components.tsv`: `component_id`, `package_file`, `purpose`, `risk_tier`;
* `profiles.tsv`: `profile_id`, `parent_profile`, `ordered_components`,
  `runtime_modes`, `conformance_suites`;
* `capabilities.tsv`: `capability_id`, `component_id`, `direct_package`,
  `commands`, `data_paths`, `probe_id`, `verification`, `exception_reason`;
* `runtime.tsv`: `mode_id`, `uid`, `gid`, `read_only`, `cap_add`, `tmpfs`,
  `network`, `writable_paths`.

`verification` is either `functional` or `presence`. A presence-only row must
have a nonempty reviewed reason. The profile component list is the complete
ordered union, not only the delta from its parent. The validator derives
negative profile boundaries from components not present in that union.

`identity.json` follows `schemas/identity-v1.schema.json`. It records schema
version, profile, standard/custom variant, sorted explicit extras, source
revision and dirty state, contract version and hash, OS and architecture, Kali
index and platform digests, every observed signed repository metadata hash,
requested and installed package-manifest hashes, hardening-policy version, and
build candidate ID. It contains no registry credential, host path, username,
environment dump, target data, final release ID, or self-referential image
digest.

`release-set.json` follows `schemas/release-set-v1.schema.json`. It records the
UTC release date and ID, source revision, contract hash, Kali index digest,
combined package-closure hash, and exactly five profile records. Each profile
record contains its multi-architecture digest, amd64 and arm64 child digests,
and hashes of its package, test, SBOM, provenance, and vulnerability evidence.
Arrays are sorted by their documented key and JSON keys are serialized with
`jq -S -c` plus one final LF before hashing. The release ID uses the UTC date,
the first seven source-revision hex characters, and the first seven combined
package-hash hex characters.

The OCI completion object uses an OCI image manifest with artifact type
`application/vnd.asrc.release-set.v1+json`, an empty OCI config, and one layer
with media type `application/vnd.asrc.release-set.v1+json`. It is tagged
`release-set-<release-id>`. The JSON, OCI artifact digest, and GitHub Release
asset must agree byte for byte.

### Target files to create, modify, or delete

#### 1. `./.dockerignore` (Modify)

Change the build context to an allowlist containing the Dockerfiles, profile
contract, package lists, and runtime scripts required by the selected build.
Exclude `.git`, design documents, workflow files, tests, fixture binaries, and
`build/` evidence so adding release automation does not enlarge every context
transfer or invalidate package stages.

#### 2. `./Dockerfile` (Modify)

Replace the profile switch and single union install with named package stages:
`core-packages`, `web-packages`, `browser-packages`,
`forensics-packages`, and `full-packages`. `browser-packages` extends web,
`forensics-packages` extends core, and `full-packages` extends browser and
installs the forensics and active-validation lists in separate steps. A
temporary forensics-parent target may exist only for the acceptance comparison
and is removed before release.

Each package step copies only its own list, runs APT against the official Kali
configuration, records the signed `InRelease` and Packages-index hashes before
cleanup, installs with `--no-install-recommends`, removes APT caches, removes
setid bits and file capabilities, and regenerates component and installed
package evidence. A final check rejects a candidate if one lineage observed
more than one repository metadata set.

Create final named targets `core`, `web`, `browser`, `forensics`, and `full`
from their matching package stages. Only these final targets copy the complete
contract, `asrc-entrypoint`, and `asrc-info`, then write identity and OCI labels.
This keeps entrypoint, label, and documentation changes after APT layers. Every
public target finishes as UID/GID 1000 with the current workdir and temporary
HOME/XDG contract.

Accept the release workflow's Kali index digest, source revision, contract
hash, build candidate, and deterministic source timestamp as build arguments.
Local builds may resolve current rolling inputs, but release builds fail if any
required identity argument or clean-source assertion is absent.

#### 3. `./Dockerfile.custom` (Create)

Add one generic derived-build Dockerfile with an explicit standard parent image
argument. It switches to UID 0 only during build, installs validated official
Kali package names, repeats cleanup and hardening, regenerates package and
repository evidence, changes the identity variant to `custom`, records sorted
extras and the parent digest, then returns to UID/GID 1000. It never accepts a
local file, URL, arbitrary APT source, or runtime-install mode.

#### 4. `./Makefile` (Modify)

Keep the existing build and smoke targets and add `validate-contract`,
`test-contract`, `test-release-set`, `preflight-*`, `conformance-*`,
`measure`, `matrix-native`, `release-evidence`, and `lint`. Make `check` remain
offline and dependency-light: recursive shell syntax checks, contract
validation, the two local test scripts, documentation/contract consistency,
JSON syntax checks, and fixture hashes. Make `lint` require the CI-provided
pinned ShellCheck and actionlint binaries. Image targets continue to call the
public scripts so local and CI behavior does not fork.

#### 5. `./README.md` (Modify)

Link to the Japanese README near the title. Replace mutable/local release
examples with GHCR immutable tag and digest examples, document the five-profile
release-set marker, and explain how to verify the matching GitHub Release,
provenance, SBOM, and vulnerability report. Keep local build examples separate
from public release references.

Document standard runtime modes from `runtime.tsv`, current-rolling custom
builds with `--add`, and a user-owned derived Dockerfile pattern for vendor or
locally built `.deb` files. State that those `.deb` variants are not validated
ASRC releases. Explain that retained images are repeatable by digest while
historical rebuilding and customization are not promised.

#### 6. `./README.ja.md` (Create)

Add a complete Japanese counterpart of the English README rather than a short
summary. Preserve commands, tag formats, profile IDs, runtime flags, security
warnings, and verification steps exactly. Link back to the English document.
`make check` compares the contract-derived profile IDs and command snippets in
both files to prevent operational drift while allowing prose translation.

#### 7. `./docs/profile-contract.md` (Create)

Document every TSV column, list encoding, ID rule, inheritance invariant,
capability ownership rule, presence-only exception review, runtime-mode rule,
and the procedure for adding an official package to a component. Include the
required validator, smoke, conformance, measurement, and documentation updates
for any contract change.

#### 8. `./docs/releases.md` (Create)

Document the weekly and emergency workflows, UTC release ID, candidate versus
complete release states, OCI release-set format, exact-digest retry behavior,
manual verification commands, attestation trust policy, vulnerability-report
limitations, and rollback by choosing an older release set. Include recovery
for partial tags, digest conflict, repository drift, runner disk failure, and a
missing GitHub Release after the registry marker was written.

#### 9. `./schemas/identity-v1.schema.json` (Create)

Define the version-1 in-image identity JSON object, required fields, SHA-256
patterns, enum values, sorted-extra representation, and `additionalProperties:
false`. Treat this as a public inspection interface used by `asrc-info --json`,
smoke, conformance, and release evidence.

#### 10. `./schemas/release-set-v1.schema.json` (Create)

Define the canonical five-profile release-set object, its exact profile IDs,
two required architectures, OCI digest patterns, evidence hashes, release ID
pattern, and `additionalProperties: false`. The release-set helper validates
both generated and downloaded JSON against these structural rules.

#### 11. `./profiles/contract.version` (Create)

Store the single integer `1` followed by LF. Include it in the canonical
contract hash and in every image identity and release set.

#### 12. `./profiles/components.tsv` (Create)

Define `core`, `web`, `browser`, `forensics`, and `active-validation`, each with
one package-list path, purpose, and risk tier. Use `active-validation` rather
than `full` as a component because `full` is a public profile composed from all
five components.

#### 13. `./profiles/profiles.tsv` (Create)

Define exactly `core`, `web`, `browser`, `forensics`, and `full`. Encode the OCI
parents `-`, `core`, `web`, `core`, and `browser` respectively; encode complete
ordered component unions; select `standard` for core and web,
`standard,browser` for browser, `forensics` for forensics, and
`standard,browser,forensics,active-full` for full; and list the required
conformance suites.

#### 14. `./profiles/capabilities.tsv` (Create)

Add one row for every direct package and every contract-visible data capability.
Map command names exactly as installed by Kali, including cases such as
`httpx-toolkit` providing `httpx`. Assign a local probe to workflow-critical
capabilities. Mark only tools that cannot safely perform a meaningful bounded
probe as presence-only and record the reviewed reason in the same row.

#### 15. `./profiles/runtime.tsv` (Create)

Define the non-root baseline, browser `SYS_CHROOT`, read-only forensics, and
root active-full modes. Encode exact permitted capabilities, temporary-space
size and flags, network assumption, and `/work` as the only persistent writable
path. No mode permits `--privileged`, host namespaces, an engine socket, SSH,
sudo, or a runtime package install.

#### 16. `./profiles/active-validation.packages` (Create)

Move the five existing direct packages from `full.packages` without changing
their names or order. This is a semantic rename only; removal experiments are
not part of the release-architecture change.

#### 17. `./profiles/full.packages` (Delete)

Delete this file after all Dockerfile, contract, validator, documentation, and
tests reference `active-validation.packages`. Verify the before/after `full`
direct-package set is identical.

#### 18. `./scripts/build.sh` (Modify)

Validate the selected profile through the contract and build its named
Dockerfile target. Resolve the engine once, invoke the storage preflight, derive
the source dirty state and contract hash, resolve the Kali image digest, pass
identity arguments, and print the final local image ID and identity summary.
The script builds only; it never pushes or creates a GitHub Release.

Require `--tag` whenever `--add` is present. Build the standard parent first,
resolve that parent to an immutable local ID, then use `Dockerfile.custom`.
Reject extras with the existing package-name grammar, sort and deduplicate
them, and reject standard local tags or release-tag patterns for a custom
variant. Multiple `--add` flags remain supported. The help output states that
historical and arbitrary `.deb` customization is outside this interface.

#### 19. `./scripts/asrc-info` (Modify)

Preserve the current single-line default for compatibility. Add `--json` to
emit the stored versioned identity without adding host or runtime state, and
add `--packages` to print the existing two-column package manifest. Unknown
options exit 2. The JSON output states through a field, not prose on stdout,
that the external OCI digest is authoritative.

#### 20. `./scripts/validate-contract.sh` (Create)

Implement the POSIX shell and `awk` validator. Validate TSV syntax and column
counts, IDs, package-file paths, duplicate rows, exactly five public profiles,
parent cycles, component reachability and order, capability ownership, direct
package coverage, commands, probes, reviewed presence exceptions, runtime mode
references, and the fixed public profile IDs. Reject tabs or newlines inside
fields and unknown enum values.

Add `--hash` to print the SHA-256 of a canonical stream containing the contract
version, four sorted TSV files, and referenced package-list contents with their
relative paths. Add `--check-docs` to assert that both READMEs contain each
profile, immutable tag form, required runtime flags, and no supported
`latest`/`rolling` pull example.

#### 21. `./scripts/preflight.sh` (Create)

Report engine name and version, storage driver/root, target profile and
platform, free bytes, current engine-store use, the measured expected peak, and
required headroom without printing unrelated environment data. Read thresholds
derived from the first native CI dry run and require at least the larger of 25%
measured peak headroom or 2 GiB free after the expected peak.

The check is read-only. On failure it prints engine-specific inspection and
operator-controlled cleanup guidance but never runs prune, remove, delete, or
garbage-collection commands. Support a report-only mode for baseline
measurement; release builds always use enforcing mode after thresholds have
been measured.

#### 22. `./scripts/smoke.sh` (Modify)

Accept an image reference plus optional expected profile, contract hash, and
image digest. Resolve a mutable input exactly once to an immutable local image
ID before any container starts. Fail identity validation before behavioral
checks when the observed profile, contract, variant, architecture, or source
does not match.

Replace the per-command container loop with one constrained shell invocation
that checks all contract-derived commands and reports every missing capability
ID together. In separate bounded invocations, assert non-root/read-only
behavior, `NoNewPrivs`, exact effective and bounding capability masks, writable
paths, absence of setid files and file capabilities, package and copyright
evidence, no exposed ports, no service entrypoint, and negative components.
Use the runtime row selected by the profile rather than hard-coded profile
branches.

#### 23. `./scripts/conformance.sh` (Create)

Run contract-selected local functional probes against one immutable image ID.
Use a temporary isolated container network only for loopback web and packet
tests; never resolve or contact a public target. Mount fixtures read-only and a
fresh output directory at `/work`; bound process count, memory, temporary
space, and probe time. Retain short stdout/stderr excerpts and a machine-readable
result keyed by capability ID.

Cover core command/data handling, a local web target, browser HTML and
JavaScript execution with `SYS_CHROOT`, read-only filesystem and packet
analysis, database-free Metasploit startup, local ExploitDB/SecLists lookups,
and a minimal raw-packet check under the active-full capability mask. Skip only
contract rows marked presence-only and include their exception reasons in the
report.

#### 24. `./scripts/measure.sh` (Create)

Measure and emit JSON plus TSV for source and image digest, architecture,
unpacked image size, compressed manifest bytes, unique compressed blobs across
the five-profile set, cold and warm pull, clean and cached build duration, peak
engine-store growth, test duration, and failed-build residue. Keep standalone
profile size separate from portfolio reuse. Refuse comparisons when source,
base digest, repository metadata, architecture, or package intent differ.

#### 25. `./scripts/release-evidence.sh` (Create)

Collect identity, requested and installed package manifests, repository
metadata hashes, contract, test results, size results, SBOM references, Grype
report metadata, action/tool versions, and copyright verification from an
immutable candidate digest. Normalize timestamps and paths, hash every output,
and write only under `build/releases/<candidate-id>/`. Redact by allowlist:
unknown fields or values resembling credentials cause failure instead of being
published.

#### 26. `./scripts/release-set.sh` (Create)

Provide `create`, `verify`, and `compare-registry` operations. `create` consumes
ten platform evidence directories, requires all tests and repository hashes to
agree, computes the combined package-closure hash and release ID, and writes
canonical JSON. `verify` checks schema, canonical bytes, exactly five profiles,
both child architectures, evidence hashes, and release ID recomputation.
`compare-registry` resolves all five immutable tags and the OCI marker and
requires exact digest equality with the JSON.

The helper is idempotent: an existing profile or release-set tag is accepted
only when its resolved digest matches. A different digest is a hard conflict;
the helper does not overwrite, delete, or retag it.

#### 27. `./scripts/vulnerability-issues.sh` (Create)

Normalize Grype JSON into one key per vulnerability ID and package, list the
affected profile/release digests, and include scanner version, database build,
distribution mapping, installed version, proposed fixed versions, and the
report hash. Use a hidden stable key in issue bodies to find and update the
same open GitHub Issue. Never include environment data, registry tokens, or
download URLs containing credentials.

For Critical or High entries, query the official Kali rolling candidate in a
fresh official Kali image and compare versions with `dpkg --compare-versions`.
Return a distinct status when the official candidate satisfies a reported fix.
The monitor workflow uses that status to dispatch one emergency rebuild per
finding/release key. Close an issue only after a later complete release-set
report no longer contains the finding, and link that release.

#### 28. `./tests/test-contract.sh` (Create)

Test the valid repository contract and isolated temporary mutations for a
duplicate profile, missing package file, unknown component, cycle, wrong
profile count, invalid package, uncovered direct package, missing probe,
unreviewed presence exception, unknown runtime mode, malformed TSV, and README
drift. Assert stable contract hashing across locale and input traversal order.

#### 29. `./tests/test-release-set.sh` (Create)

Use synthetic amd64/arm64 evidence with no registry or network dependency to
test canonical ordering, release ID calculation, missing profile/architecture,
evidence hash mismatch, repository drift, failed test status, malformed digest,
same-digest retry, different-digest conflict, and release-set tampering. Test
OCI packaging through a temporary OCI layout when the pinned ORAS binary is
available.

#### 30. `./tests/fixtures/README.md` (Create)

Describe how each fixture was generated, its synthetic content, expected probe
results, license, maximum permitted size, and regeneration review. State that
fixtures contain no captured target traffic, credentials, personal data, live
malware, exploit payload, or third-party copyrighted sample.

#### 31. `./tests/fixtures/SHA256SUMS` (Create)

Record hashes for every committed fixture. `make check` verifies them before a
container can mount the files.

#### 32. `./tests/fixtures/web/index.html` (Create)

Add a small deterministic local HTTP page with known paths, headers, links, and
tokens used by bounded nmap HTTP scripts, httpx, katana, ffuf, and scanner
probes. It contains no active script or remote reference.

#### 33. `./tests/fixtures/web/nuclei.yaml` (Create)

Add one local-only Nuclei template that matches the fixture's unique response
marker. Pin the template syntax version through the capability contract and
fail clearly when Kali's Nuclei changes incompatibly.

#### 34. `./tests/fixtures/browser/index.html` (Create)

Add self-contained HTML and JavaScript that changes a known DOM node after
execution. The browser probe serves it only on the isolated test network and
asserts the changed DOM, proving more than Chromium process startup.

#### 35. `./tests/fixtures/forensics/sample-fat.img` (Create)

Add a minimal synthetic FAT disk image with one known text file and partition
metadata suitable for `mmls`, `fls`, file carving, and hash checks. Keep it
small, document its generation, and verify its committed hash.

#### 36. `./tests/fixtures/forensics/sample.pcap` (Create)

Add a minimal synthetic packet capture containing only documentation-address
traffic and a known payload. Use it for read-only `tshark` and `tcpdump`
parsing; never replay it or contact the encoded addresses.

#### 37. `./tests/fixtures/forensics/sample.jpg` (Create)

Add a generated one-pixel image with controlled EXIF fields for `file` and
ExifTool checks. Its documented generator and hash prove it is not copied from
a user or investigation.

#### 38. `./tests/fixtures/forensics/sample.yar` (Create)

Add a harmless YARA rule that matches the fixed marker in
`sample-payload.txt`. It must not encode a real malware signature.

#### 39. `./tests/fixtures/forensics/sample-payload.txt` (Create)

Add the harmless marker and structured bytes used by YARA, strings, binwalk,
and hashing probes. The expected findings are listed in the fixture README.

#### 40. `./.github/workflows/check.yml` (Create)

Run on pull requests and pushes with read-only repository permissions. Pin all
actions by full commit SHA. Install checksum-verified pinned ShellCheck and
actionlint binaries, run `make check` and `make lint`, then
build/smoke/conformance the affected native profile lineage. A package-list or
Dockerfile change expands to all affected profiles; workflow-only and
documentation-only changes do not claim image validation.

Do not expose package-write, issue-write, attestation, or OIDC permissions in
pull-request jobs. Upload bounded failure reports only after the redaction
allowlist succeeds.

#### 41. `./.github/workflows/release.yml` (Create)

Support `workflow_dispatch` for dry run, normal manual release, and emergency
reason, then add the weekly schedule after the native dry run passes. Use UTC
for release dates. Resolve the Kali multi-platform index digest once, then run
five-profile matrices on `ubuntu-24.04` and `ubuntu-24.04-arm`. Each job runs
preflight, build, identity check, smoke, conformance, evidence, Syft SPDX JSON,
and Grype JSON; it pushes only a workflow-scoped candidate reference.

Use separate least-privilege jobs for build, aggregation/publication,
attestation, issue update, and GitHub Release publication. The aggregator
requires all ten results, identical signed repository metadata, and successful
evidence validation. It creates five multi-architecture indexes, accepting
only matching existing final tags; generates and verifies `release-set.json`;
attaches provenance and SBOM attestations with pinned `actions/attest`; pushes
the OCI release-set marker with a pinned ORAS version; then publishes the
matching GitHub Release and report assets. A failure after any write resumes by
exact digest and never moves a tag.

The scheduled job never prunes runner or registry state. Candidate references
remain non-release implementation artifacts and are excluded from user docs.
Final publication uses only `GITHUB_TOKEN`, OIDC, and repository-scoped
permissions; there is no Docker Hub credential or signing key.

#### 42. `./.github/workflows/vulnerability-monitor.yml` (Create)

Run daily and by manual dispatch. Resolve the newest complete GitHub Release,
download and verify its release-set marker and SBOM hashes, refresh Grype's
database, rescan the recorded digests, and call
`vulnerability-issues.sh`. Grant read-only contents/packages plus issue-write;
grant `actions: write` only to the isolated emergency-dispatch job. GitHub's
workflow-dispatch endpoint requires Actions write permission, and
`workflow_dispatch` events created with `GITHUB_TOKEN` are allowed to start a
new run.

When an official Kali candidate satisfies a Critical or High fixed version,
dispatch `release.yml` once with the stable finding/release key. Do not loop on
the same key, patch an existing image, or introduce a non-Kali package. A scan
or feed error updates a monitoring issue and does not claim that the release is
clean.

#### 43. `./.github/dependabot.yml` (Create)

Enable monthly GitHub Actions updates so pinned action commits receive reviewable
pull requests. Do not configure language-package updates because the runtime
dependency set is owned by Kali package lists and the weekly rolling build.

### Verification plan

Run verification in the order below and retain machine-readable outputs by
immutable image digest:

1. **Static and contract:** `make check` must pass with no network. It covers
   shell syntax, TSV validation, schema JSON, fixture hashes, contract mutation
   tests, release-set unit tests, README parity, and forbidden-content checks.
   CI then runs `make lint` with checksum-verified pinned ShellCheck and
   actionlint binaries.
2. **Native local build:** run `make build-core build-web build-browser
   build-forensics build-full`, followed by every `smoke-*` and
   `conformance-*` target. The commands required by project guidance remain
   visible as individual targets even when `matrix-native` runs them together.
3. **Identity and safety:** confirm stale or wrong-profile tags fail before
   probes; custom extras cannot overwrite standard tags; all profiles run with
   their exact UID, read-only, `NoNewPrivs`, capability, writable-path, port,
   setid, file-capability, service, package, and copyright contracts.
4. **Graph equivalence:** compare old and new installed package manifests and
   capability results under identical inputs. Direct and resolved package sets
   must match per profile. Unique compressed bytes must improve by at least 20%
   and no standalone image may grow by more than 5% without recorded metadata
   overhead or package evidence.
5. **Cache behavior:** change only `asrc-entrypoint`, `asrc-info`, one README,
   and an OCI label in isolated test commits. No APT layer may rerun. Change one
   component package list and verify only its profile lineage rebuilds.
6. **Native CI dry run:** all ten profile/platform jobs pass on public runners.
   Record peak disk and confirm at least 25% measured-peak or 2 GiB post-build
   headroom, whichever is larger. Failure blocks enabling the schedule.
7. **Supply-chain evidence:** verify every released child and profile digest,
   SPDX JSON, Grype report, provenance/SBOM attestation, package manifest,
   repository hash, contract hash, and copyright result. Verify evidence
   contains no secret-like or host-specific field.
8. **Publication recovery:** interrupt after fewer than five final profile tags,
   confirm there is no release-set marker or GitHub Release, rerun, accept exact
   matches, and complete the set. Inject a different existing digest and
   confirm publication stops without overwrite.
9. **Clean-client acceptance:** anonymously pull each profile by immutable tag
   and digest, pull and validate the OCI release-set JSON, verify attestations
   against the repository identity, and execute documented runtime examples on
   both supported architectures.
10. **Rollback:** select the preceding complete release-set JSON, resolve all
    five retained digests, and run a representative smoke without rebuilding or
    moving any tag.

The implementation is complete only after these checks pass, the first
complete release is visible in GHCR and GitHub Releases, and the English and
Japanese instructions reproduce the same verification result.

*Drafted with EGM*
