# Consumer-owned derived images

[日本語](derived-images.ja.md)

These recipes add tools outside Kali's signed package inventory to a
consumer-owned image. Standard ASRC profiles remain unchanged. Install only
during the build, return to UID 1000 and keep the runtime filesystem read-only.
The examples are templates, not tested or supported combinations of third-party
tool releases. Select and validate exact versions for your workflow.

## Choose and pin the parent

Use `forensics` for offline memory analysis, `web` for BBOT, and `browser` for
Playwright CLI. Select the parent digest for the target platform from a verified
release's `release-set.json`; see [release verification](releases.md). Set
`ASRC_IMAGE` to that full `ghcr.io/hayaenfj/asrc@sha256:...` reference. Do not
use a mutable tag as the recorded parent.

Keep each recipe in its own directory outside the ASRC source tree. Resolve
locks in a Linux build environment matching the parent's architecture and
Python/Node versions, and retain the locks in your own repository. Recreate and
test them for each supported platform. Use Docker instead of Podman if preferred.

## Python tools: Volatility 3 or BBOT

[Volatility 3](https://github.com/volatilityfoundation/volatility3#installing)
and [BBOT](https://www.blacklanternsecurity.com/bbot/Stable/)
can be installed in a dedicated Python virtual environment. In the matching
build environment, set `TOOL` to `volatility3` or `bbot`, and `TOOL_VERSION` to
the exact release you have reviewed. Generate a lock of transitive dependencies
with [pip-tools](https://pip-tools.pypa.io/en/stable/):

```sh
: "${TOOL:?Set volatility3 or bbot}" "${TOOL_VERSION:?Set an exact version}"
printf '%s==%s\n' "$TOOL" "$TOOL_VERSION" > requirements.in
python3 -m venv .lockenv
.lockenv/bin/python -m pip install pip-tools
.lockenv/bin/pip-compile --generate-hashes --output-file requirements.lock requirements.in
```

Record the lock-generator version as part of your build inputs. Review the
lock's package sources and hashes. Save this as `Dockerfile.python` beside
`requirements.lock`:

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY requirements.lock /opt/asrc-extra/requirements.lock
RUN python3 -m venv /opt/asrc-extra/venv \
 && /opt/asrc-extra/venv/bin/python -m pip install --no-cache-dir \
      --require-hashes --only-binary=:all: -r /opt/asrc-extra/requirements.lock \
 && /opt/asrc-extra/venv/bin/python -m pip freeze --all \
      > /usr/local/share/asrc/python-packages.txt
ENV PATH="/opt/asrc-extra/venv/bin:${PATH}"
USER 1000:1000
WORKDIR /work
```

This recipe accepts wheels only, so a dependency without a matching wheel fails
the build. If you need source builds, prepare reviewed wheels with pinned build
dependencies in a separate builder and retain their hashes; don't simply remove
the constraint and assume the lock covers isolated build dependencies.

```sh
: "${ASRC_IMAGE:?Set the verified parent digest}"
podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" \
  -f Dockerfile.python -t asrc:python-extra .
podman run --rm --read-only --network none --cap-drop ALL \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m asrc:python-extra vol --help
```

For BBOT, use the same build with its own lock and replace `vol --help` with
`bbot --help`. A help command confirms startup only.

For Volatility, obtain the symbol tables and plugins needed for your captured
OS in advance and record their versions/hashes. Mount symbols and memory dumps
read-only, write results/cache under `/work`, and use `--offline`,
`--symbol-dirs /symbols` and `--cache-path /work/cache` when invoking `vol`.
Test a representative dump/plugin without network access. This adds offline
analysis; it does not enable live host-memory acquisition or kernel drivers.

For BBOT, choose the exact modules/preset first. Its Python package does not
include all module executables, data or system dependencies. Inspect those
requirements for the pinned BBOT release, add available signed Kali packages
through ASRC's `--add` builder, and pin the resulting parent. Put any remaining
reviewed dependencies/data in the derived image during the build. Configure
BBOT's home/output paths under writable `/work` and supply API credentials only
at runtime. Use [`--no-deps`](https://www.blacklanternsecurity.com/bbot/Stable/scanning/advanced/)
for actual scans to disable its dependency installer. Don't add sudo or allow
runtime downloads as a workaround. Verify the selected modules on an authorized
local fixture; `bbot --help` does not establish module readiness.

## Playwright CLI

Use the `browser` parent, which supplies Node.js, npm and
`/usr/bin/chromium-headless-shell`. Check your selected CLI's Node requirements;
the [upstream installation guide](https://playwright.dev/agent-cli/installation)
currently requires Node 20 or newer. Set `PLAYWRIGHT_CLI_VERSION` to an exact
reviewed release and generate `package.json` / `package-lock.json` in the
matching build environment:

```sh
: "${PLAYWRIGHT_CLI_VERSION:?Set an exact version}"
npm init -y
npm install --package-lock-only --save-exact "@playwright/cli@$PLAYWRIGHT_CLI_VERSION"
```

Save the following as `Dockerfile.playwright`. It uses
[`npm ci`](https://docs.npmjs.com/cli/v11/commands/npm-ci/) to install the lock
without resolving new versions. Review any installation scripts required by
your chosen release before changing `--ignore-scripts`.

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY package.json package-lock.json /opt/asrc-playwright/
RUN cd /opt/asrc-playwright \
 && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm ci --omit=dev --ignore-scripts \
 && npm ls --all --json > /usr/local/share/asrc/npm-packages.json \
 && npm cache clean --force
ENV PATH="/opt/asrc-playwright/node_modules/.bin:${PATH}"
USER 1000:1000
WORKDIR /work
```

Use this `playwright.json` via `--config=/work/playwright.json` on `open`.
The [configuration reference](https://playwright.dev/agent-cli/configuration)
documents executable selection and sandbox settings:

```json
{
  "browser": {
    "browserName": "chromium",
    "launchOptions": {
      "executablePath": "/usr/bin/chromium-headless-shell",
      "headless": true,
      "chromiumSandbox": true
    }
  }
}
```

```sh
: "${ASRC_IMAGE:?Set the verified browser parent digest}"
podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" \
  -f Dockerfile.playwright -t asrc:playwright .
podman run --rm --read-only --network none --cap-drop ALL --cap-add SYS_CHROOT \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m -v "$PWD:/work:rw" \
  asrc:playwright sh -c \
  'playwright-cli open about:blank --config=/work/playwright.json && playwright-cli close'
```

The work directory must be writable by UID 1000. Keep multi-command sessions
in the same running container; separate `podman run --rm` calls do not retain
the browser process. Test a local page's JavaScript and screenshots as well.
ASRC's system Chromium is not Playwright's version-matched browser, so verify
compatibility for the pinned pair. If incompatible, prepare a reviewed,
version-matched browser and its dependencies at build time instead. Do not run
`install` / `install-browser` or fetch packages at runtime, disable the sandbox,
or add `--privileged` to make a failing combination work.

## Vendor or locally built .deb files

Use a separate directory containing a reviewed `tool.deb` for the target CPU
and a trusted `tool.deb.sha256` whose filename field is exactly `tool.deb`.
Verify the vendor's signature or other trusted provenance separately: a checksum
you calculate yourself detects changes, not a trustworthy publisher. Debian
maintainer scripts run as root during the build, so review the package first.

Save this as `Dockerfile.deb`. It reuses ASRC's install helper to resolve
dependencies from signed Kali repositories, suppress service startup, remove
setid/file capabilities and regenerate the Debian package inventory. The local
`.deb` itself is **not** authenticated by Kali's repository signature.

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY tool.deb tool.deb.sha256 /opt/asrc-extra/deb/
RUN set -eu; cd /opt/asrc-extra/deb; \
    sha256sum -c tool.deb.sha256; \
    printf '/opt/asrc-extra/deb/tool.deb\n' > /usr/local/share/asrc/build-packages; \
    sh /usr/local/lib/asrc/install-component.sh custom-deb; \
    jq --arg hash "$(sha256sum /usr/local/share/asrc/packages.tsv | cut -d ' ' -f 1)" \
      '.packages_sha256=$hash | .variant="custom"' \
      /usr/local/share/asrc/identity.json > /usr/local/share/asrc/identity.new.json; \
    mv /usr/local/share/asrc/identity.new.json /usr/local/share/asrc/identity.json
USER 1000:1000
WORKDIR /work
```

Build with `podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" -f Dockerfile.deb
-t asrc:vendor-tool .`, then run `ASRC_ENGINE=podman scripts/smoke.sh
asrc:vendor-tool` from your ASRC checkout. The identity hash must be refreshed
along with `packages.tsv` or smoke will reject the derived image; `variant`
is marked custom. Other inherited provenance fields still describe the parent.
Retain the package checksum and source in your own evidence and run the new
tool's functional check too. A normal APT dependency failure is not a reason to
use `--allow-unauthenticated` or bypass dependencies with `dpkg --force-*`.

## Record and verify your layer

Preserve ASRC's package manifest and copyright files, plus all added tool license
texts. The Python/npm inventories above supplement `packages.tsv`; it only
lists Debian packages. Inherited `asrc-info` metadata describes the parent and
does not certify or inventory these additions. Record the parent digest, locks,
external artifact hashes, tool inventories and resulting derived-image digest
in your own build evidence. If you add Debian packages, refresh their manifest
and hardening too. Scan the final derived image and run the parent's smoke and
conformance suites plus the added tool's representative workflow on each target
architecture. Parent attestations do not cover the derived layer. The release
and triage limitations documented for the selected parent still apply.
