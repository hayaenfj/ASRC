# ASRC agent guidance

ASRC is an agent-only OCI runtime, not a human workstation. Keep it non-interactive, immutable by default and independent of any orchestrator. The default user is non-root; an active `full` run may explicitly override it to UID 0 with only the capabilities required by that command.

- Use only the official Kali image and signed Kali packages.
- Add ordinary tools to a profile or through the validated builder. Do not add wrappers for individual security tools.
- Runtime containers do not install packages. Build a new image and record its digest and package manifest.
- Do not add a desktop, SSH server, systemd service, sudo workflow, embedded credential, `--privileged` dependency or container-engine socket.
- Preserve `/usr/share/doc/*/copyright` and `/usr/local/share/asrc/packages.tsv`.
- Run `make check`; image changes also require the relevant `make build-* smoke-*` targets.
