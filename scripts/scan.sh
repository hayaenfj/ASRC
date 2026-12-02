#!/bin/sh
set -eu
source=${1:?usage: scan.sh SOURCE OUTPUT_DIRECTORY}
output=${2:?usage: scan.sh SOURCE OUTPUT_DIRECTORY}
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tools=${ASRC_SCANNER_BIN:-"$root/build/tools"}
mkdir -p "$output"
export SYFT_CHECK_FOR_APP_UPDATE=false GRYPE_CHECK_FOR_APP_UPDATE=false
trap 'rm -f "$output/grype.raw.json" "$output/sbom.syft.raw.json"' EXIT HUP INT TERM
case "$source" in
    containers-storage:*) set -- --from containers-storage "${source#containers-storage:}" ;;
    *) set -- "$source" ;;
esac
"$tools/syft" scan "$@" -q -o "syft-json=$output/sbom.syft.raw.json" -o "spdx-json=$output/sbom.full.spdx.json"
jq -c 'del(.descriptor.configuration)' "$output/sbom.syft.raw.json" > "$output/sbom.syft.json"
# Attest a package-only view; retain the complete software and file catalogs.
jq -c -f "$root/scripts/package-sbom.jq" \
    "$output/sbom.full.spdx.json" > "$output/sbom.spdx.json"
test "$(jq '.packages|length' "$output/sbom.full.spdx.json")" = "$(jq '.packages|length' "$output/sbom.spdx.json")"
jq -e '.spdxVersion == "SPDX-2.3" and (.packages | length > 0)' "$output/sbom.spdx.json" >/dev/null
"$tools/grype" "sbom:$output/sbom.syft.json" -q -o json --file "$output/grype.raw.json"
# Remove host configuration/cache paths, retaining findings and DB provenance.
jq 'del(.descriptor.configuration, .descriptor.dbStatus.location, .descriptor.dbStatus.path, .descriptor.db.location, .descriptor.db.path, .descriptor.db.status.path, .descriptor.db.status.location)' "$output/grype.raw.json" > "$output/vulnerabilities.json"
rm -f "$output/grype.raw.json"
"$tools/grype" db status -o json | jq 'del(.location, .path)' > "$output/grype-db.json"
jq -n --arg syft "$("$tools/syft" version -o json | jq -r .version)" \
    --arg grype "$("$tools/grype" version -o json | jq -r .version)" \
    --slurpfile report "$output/vulnerabilities.json" \
    '{syft_version:$syft,grype_version:$grype,policy:"report-only-kali-mapping-unvalidated",coverage_warning:"Kali OS matching is unvalidated; zero findings do not establish absence of vulnerabilities.",distribution:$report[0].distro,findings:($report[0].matches|group_by(.vulnerability.severity)|map({severity:.[0].vulnerability.severity,count:length}))}' \
    > "$output/scan-summary.json"
(cd "$output" && shasum -a 256 sbom.spdx.json sbom.full.spdx.json sbom.syft.json vulnerabilities.json grype-db.json scan-summary.json > scan.sha256)
