#!/bin/sh
set -eu
evidence=${1:?usage: release-notes.sh EVIDENCE_DIRECTORY}
printf '%s\n' 'Development preview. All five profiles passed native amd64/arm64 smoke and representative local functional probes.' '' \
    'Includes attested package SPDX SBOMs and report-only Grype scans. Pin digests from release-set.json and verify attestations.' '' \
    'These are scanner match counts, not deduplicated or confirmed exploitable vulnerabilities. Kali OS matching is unvalidated; language-package findings also require review. Zero matches do not establish absence of vulnerabilities.' '' \
    '| Profile | Architecture | Critical candidates | High candidates |' \
    '| --- | --- | ---: | ---: |'
for profile in core web browser forensics full; do
    for arch in amd64 arm64; do
        jq -er --arg profile "$profile" --arg arch "$arch" \
            '[$profile,$arch,([.findings[]|select(.severity=="Critical")|.count]|add//0|tostring),([.findings[]|select(.severity=="High")|.count]|add//0|tostring)] | "| " + join(" | ") + " |"' \
            "$evidence/evidence-$profile-$arch/scan-summary.json"
    done
done
