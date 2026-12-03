# ASRC — Agent Security Runtime Container

[日本語](README.ja.md)

ASRC is a minimal OCI runtime for AI security agents. It supplies inspectable Kali CLI tools without a desktop, human login environment, embedded agent or runtime package installation. Images default to non-root; the opt-in active mode may run a single `full` container command as root with narrowly selected capabilities.

ASRC is an image package, not an orchestrator. The caller owns authorization, scope, credentials, network policy, command history and evidence. A consumer such as Shirubeki can derive its worker image from ASRC and add its own agent.

LLM red-team frameworks such as DeepTeam and PyRIT are separate orchestration packages, not ASRC profiles. They may use ASRC as a lower-level runtime, but provider SDKs, model credentials, attack scenarios and evaluation storage remain outside this image.

## Project status

ASRC is a development preview. GitHub Actions now defines native amd64/arm64 CI
and weekly/manual GHCR publication. All ten native profile/platform combinations passed
the [first hosted CI run](https://github.com/hayaenfj/ASRC/actions/runs/46842170526).
See [CI and image publication](docs/releases.md)
for release tags, digest pinning, provenance verification and current limits.

| Environment | Build | Smoke |
| --- | --- | --- |
| Native arm64 (Podman) | All five profiles passed | All five passed |
| Native amd64 (Podman, GitHub Actions) | All five profiles passed | All five passed |
| amd64 under QEMU on arm64 | All five profiles passed | core, web and forensics passed; browser and full failed at Chromium sandbox startup |

The QEMU environment failed the user-namespace operation required by the browser
probe. Native amd64 passed the same smoke on GitHub Actions. Keep the documented sandbox
requirements when evaluating browser/full. See [amd64 verification](docs/amd64-verification.md)
for the results and [implementation progress](docs/implementation-progress.md)
for completed and remaining work.

## Images

| Profile | Purpose | Contents |
| --- | --- | --- |
| `core` | smallest reusable base | TLS, DNS/HTTP, Git, jq, ripgrep and Python |
| `web` | default application inspection | core plus reconnaissance and security scanner CLIs |
| `browser` | browser-assisted inspection | web plus Node.js and Chromium headless shell |
| `forensics` | offline evidence analysis | core plus disk, file, metadata and packet-analysis CLIs |
| `full` | opt-in complete runtime | web, browser and forensics plus Metasploit, ExploitDB, Hydra, Masscan and SecLists |

The official arm64 Kali base measured about 148 MB locally. On 2026-12-01, Podman reported about 370 MB for `core`, 844 MB for `web`, 1.70 GB for `browser` and 706 MB for `forensics`. The combined `full` image is materially larger than any individual profile. Exact size changes with Kali rolling packages and architecture; measure the built image instead of treating these as fixed release sizes.

The default inventory covers common reconnaissance, web assessment, headless-browser and offline evidence-analysis workflows. The `web` profile includes `nmap`, `nuclei`, `httpx`, `subfinder`, `katana`, `ffuf`, `dalfox` and `sqlmap`; `browser` adds headless-browser support. The independent `forensics` profile includes The Sleuth Kit, EWF tools, YARA, binary and metadata analysis, file carving, and packet-analysis CLIs. `full` combines every profile and adds the active-validation tools. ASRC uses the corresponding signed Kali packages. Product-specific services, MCP servers, report helpers and embedded agents are intentionally excluded. Dedicated memory-analysis frameworks, BBOT and Playwright CLI are excluded from the base profiles because Kali does not currently provide all of them as signed packages; a consumer that needs them should add a pinned derived layer.

`full` is intentionally offensive-capable so an authorized agent can verify exploitability and then confirm a fix. ASRC does not decide who or what may be tested: the caller must enforce target scope, approvals, network egress, rate limits and command/evidence retention.

ASRC deliberately does not use the broad `kali-linux-core` or `kali-linux-headless` metapackages: they pull SSH, sudo, human login tooling and server packages that an agent runtime does not need. The curated profiles keep the useful Kali tools without turning the image into a general-purpose Kali installation. `full` still contains PostgreSQL as a Metasploit dependency, but service startup is blocked and no port is exposed.

## Published preview images

Images are public at `ghcr.io/hayaenfj/asrc` for amd64 and arm64. Select a profile
and release from [GitHub Releases](https://github.com/hayaenfj/ASRC/releases).
For example, this verified preview can be pulled with:

```sh
podman pull ghcr.io/hayaenfj/asrc:web-2026.12.02-322545d-r46857678678a1
```

The matching `release-set.json` lists all profile and platform digests. Verify
the [release provenance](docs/releases.md) and pin a digest for an investigation.
GitHub Actions checks pull requests and pushes; weekly publication runs on
Monday at 03:17 UTC and can also be started manually. New releases include
attested package SBOMs, report-only vulnerability scans and representative local
functional probes. See [coverage and limitations](docs/conformance-and-scanning.md);
Kali vulnerability mapping remains unvalidated and zero matches do not mean clean.

## Build and verify

The host needs Git, Make, jq, a POSIX shell and standard Unix utilities
(including `shasum`), plus a running Podman or Docker engine for Linux
containers. `make check` needs no engine. On macOS/Windows, start the engine's
Linux VM first and allocate storage for the image layers and build intermediates;
the measured image sizes above are not peak-disk requirements. Browser/full
execution also needs working unprivileged user namespaces for Chromium's sandbox.
Podman is verified; Docker remains unverified. Use native amd64/arm64 when
validating releases.

```sh
make build-web
make smoke-web
# Optional browser runtime:
make build-browser
make smoke-browser
# Optional offline evidence-analysis runtime:
make build-forensics
make smoke-forensics
```

`ASRC_ENGINE=podman` (or `make ENGINE=podman`) selects Podman explicitly. The runtime user is UID 1000, setuid/setgid bits and file capabilities are removed, and the baseline smoke test uses a read-only root filesystem with all capabilities dropped. Profile-specific smoke tests add only the capabilities documented below.

Select a platform explicitly with `--platform linux/amd64` or `linux/arm64`
(also available through `ASRC_PLATFORM`). Explicit platform builds default to
separate tags such as `asrc:core-amd64`; an explicit `--tag` is preserved.
Smoke checks the image architecture against its in-image identity and executes
using that platform. Cross-platform execution requires an existing emulator;
its results do not replace native release verification.

```sh
ASRC_ENGINE=podman scripts/build.sh --profile core --platform linux/amd64
ASRC_ENGINE=podman scripts/smoke.sh asrc:core-amd64 core
```

## Add a tool

Local builds default to the official Kali rolling base. To select a known base,
set `ASRC_KALI_IMAGE=docker.io/kalilinux/kali-rolling@sha256:...` when invoking
`scripts/build.sh`. This pins the base image only: APT still resolves current
rolling packages during uncached install stages. Retain the resulting image
digest for exact reuse; a base digest is not a historical package lock.

Create a derived, cached image rather than installing into a running inspection:

```sh
scripts/build.sh --profile web --add amass --tag asrc:web-amass
scripts/smoke.sh asrc:web-amass
```

`--add` requires an explicit custom tag and cannot overwrite the standard local
profile tags. Repeat the flag for several packages, for example
`--add amass --add dnsrecon`. Package stages follow `profiles/profiles.tsv`: `core -> web ->
browser -> full`, with `core -> forensics` independent. Each row lists only the
components added after its parent; `make check` checks the Dockerfile against it.
`podman run --rm asrc:web asrc-info --json` prints source revision, contract hash, architecture, explicit
extras, and installed-package manifest hash. `asrc-info --packages` prints the
package inventory. Local builds with uncommitted files are marked dirty.

For memory-analysis tools (Volatility 3 example), BBOT and Playwright CLI, see
[derived-image recipes](docs/derived-images.md). They cover dependency locks,
build-time installation, non-root execution and checks for the added layer.

Vendor or local `.deb` files can be installed at build time in a user-owned
derived Dockerfile. The consumer owns package provenance, dependency resolution,
hardening, inventory updates and conformance for that added layer; the validated
ASRC builder does not verify it. Historical rolling packages may no longer be
available.

Package names are validated and resolved only through Kali's signed repository. Each image records installed versions in `/usr/local/share/asrc/packages.tsv`, its profile in `/usr/local/share/asrc/profile`, and package license texts under `/usr/share/doc/*/copyright`.

The agent may request a missing package, but an external builder performs the image mutation. Standard inspections stay non-root; active `full` commands elevate explicitly. Both use an immutable package set identified by the image digest.

## Runtime contract

For a non-root, offline command using a previously pulled image pinned by
digest, create an output directory and run:

```sh
: "${ASRC_IMAGE:?Set the verified image digest}"
mkdir -p work
podman run --rm --read-only --network none --cap-drop ALL \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m -v "$PWD/work:/work:rw" \
  "$ASRC_IMAGE" sh -c 'asrc-info --json > /work/runtime.json'
```

The mounted directory must be writable by container UID 1000. For rootless
Linux Podman, [`--userns=keep-id:uid=1000,gid=1000`](https://docs.podman.io/en/latest/markdown/podman-run.1.html)
maps the caller to that UID/GID; VM and other engine mappings may differ.
Mount evidence separately read-only (for example `-v "$PWD/evidence:/evidence:ro"`).
On SELinux hosts, a dedicated private mount may also need `:Z` relabeling.
`/tmp` (including HOME/cache) disappears when the container exits; save results
under `/work`. The entrypoint runs the supplied command and returns its exit
status. With no command, it prints `asrc-info`. For online tools, replace
`--network none` with a caller-controlled network; ASRC itself does not enforce
target scope.

- Pass the agent command as the container command.
- Mount one writable work directory at `/work`.
- Standard mode runs as UID 1000 with a read-only root filesystem, a bounded `/tmp`, `no-new-privileges`, dropped capabilities, process/memory limits and an explicit network policy.
- `browser` adds only `SYS_CHROOT` so Chromium can retain its own process sandbox; it does not require `SYS_ADMIN` or `--no-sandbox`.
- `forensics` analyzes mounted evidence as UID 1000 without added capabilities. Mount source evidence read-only and write derived artifacts only under `/work`.
- An active `full` command may override the user to UID 0 and add only `NET_RAW` and/or `NET_ADMIN` when the selected tool needs raw packets. Never use `--privileged`, host namespaces, a container-engine socket or broad host mounts.
- Inject credentials at runtime; never bake them into an ASRC image.
- Pin the resulting image digest for an engagement.

For example, an isolated lab runner can grant raw-packet access to one command without making the container privileged:

```sh
podman run --rm --user 0:0 --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m \
  --cap-drop ALL --cap-add NET_RAW --cap-add NET_ADMIN \
  --security-opt no-new-privileges --network lab \
  asrc:full nmap -sS target
```

ASRC's source is MIT licensed. Kali and installed tools retain their own licenses in the image.
