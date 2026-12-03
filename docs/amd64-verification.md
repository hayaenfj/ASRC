# amd64 verification — 2026-12-02

Update: [native GitHub Actions CI](https://github.com/hayaenfj/ASRC/actions/runs/46842170526)
subsequently passed build and smoke for all five profiles on both native amd64
and arm64. The QEMU observations below remain a record of the local limitation.
The native build/smoke gap is closed. Representative functional conformance was
also subsequently published and verified for all ten native combinations; see
[conformance and scanning](conformance-and-scanning.md#verified-publication).

## Environment and scope

The available machine and Podman VM are arm64/aarch64. amd64 execution uses
the existing binfmt registration for `/usr/bin/qemu-x86_64-static`, QEMU 8.2.7.
The Podman client is 6.2.1. These results do not satisfy the design's native
amd64 release gate.

The official amd64 Kali base resolved to
`docker.io/kalilinux/kali-rolling@sha256:0ceb4a9b0053cfce15826580b25f647be22d781b88eaab584a6245ba6e10a7b3`.
Package lists were unchanged. Platform builds use separate `asrc:<profile>-amd64`
tags, preserving the standard arm64 profile tags. Build/smoke logs for this run
are temporarily retained under `/tmp/asrc-amd64.rAtCKo/`.

## Reproduction

```sh
for profile in core web browser forensics full; do
    ASRC_ENGINE=podman scripts/build.sh --profile "$profile" --platform linux/amd64
    ASRC_ENGINE=podman scripts/smoke.sh "asrc:$profile-amd64" "$profile"
done
```

`ASRC_PLATFORM=linux/amd64` is also supported by the builder. An explicit
`--tag` is honored. Smoke verifies the OCI architecture, in-image architecture,
and `dpkg --print-architecture`, then runs the image using its declared platform.
The browser probe has a 120-second timeout and retains stderr.

## Results

| Profile | Packages | Local image ID (prefix) | Build | Complete smoke |
| --- | ---: | --- | --- | --- |
| core | 172 | `2dcef9a56108` | Pass | Pass |
| web | 256 | `af0997a51935` | Pass | Pass |
| browser | 728 | `96f39315b37f` | Pass | Fail: Chromium sandbox |
| forensics | 252 | `bfa4bf84e9d1` | Pass | Pass |
| full | 926 | `79f1a9386f66` | Pass | Fail: Chromium sandbox |

The baseline identity, package hash, command presence, non-root/read-only,
NoNewPrivs, zero effective/bounding capability masks, setid and file-capability
checks passed for every image. Browser/full then failed at the browser probe.
No runtime package or capability requirements were relaxed.

Full's active probe, which follows the failed browser step in the smoke script,
was run independently and passed: UID 0, NoNewPrivs 1, effective and bounding
masks `0000000000003000` (NET_RAW and NET_ADMIN), and Masscan 1.3.2 startup
under a 30-second bound with networking disabled. This is not a raw-packet
functional conformance test.

The standard `asrc:<profile>` tags still resolve to arm64. Differences in package
counts between architectures were recorded rather than treated as equality
failures; the direct package lists are unchanged.

## Browser sandbox diagnosis

The amd64 browser image builds, but Chromium exits with `No usable sandbox!`.
Under the same invocation policy (`--read-only`, UID 1000, `--cap-drop ALL`,
`--cap-add SYS_CHROOT`, `no-new-privileges`, network disabled), this local probe
produced:

| Image | Probe | Result |
| --- | --- | --- |
| arm64 browser | `unshare --user --map-root-user true` | exit 0 |
| amd64 browser under QEMU | `unshare --user --map-root-user true` | exit 1, `Invalid argument` |

This establishes a namespace-operation difference in this emulated environment;
it does not prove that native amd64 has the same failure. Sandbox requirements
were preserved. No `--no-sandbox`, `SYS_ADMIN`, or privileged workaround was used.

## Supporting checks

- `make check` and `git diff --check`: passed.
- All five existing arm64 smoke targets: passed after the smoke changes.
- Platform forwarding, default architecture-specific tags, explicit custom tags,
  invalid platforms, and reserved extra-package tags: tested with a mock engine.
- The initially added architecture assertion had a shell quoting defect. It was
  corrected; core smoke subsequently passed on both amd64 and arm64.

The local emulation results alone do not establish native amd64 release
validation. The later native results linked above provide build/smoke and
representative functional validation; full per-tool coverage remains incomplete.
