#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -f "$scratch/input.json" "$scratch/output.json"; rmdir "$scratch"' EXIT HUP INT TERM
jq -n '{documentNamespace:"https://example.invalid/test",creationInfo:{creators:["Tool: fixture"]},
    files:[{SPDXID:"SPDXRef-File-a"}],
    packages:[{SPDXID:"SPDXRef-Package-a",name:"a",licenseDeclared:"MIT",filesAnalyzed:true,hasFiles:["SPDXRef-File-a"],packageVerificationCode:{}},{SPDXID:"SPDXRef-Package-b",name:"b",licenseDeclared:"Apache-2.0"}],
    relationships:[{spdxElementId:"SPDXRef-Package-a",relatedSpdxElement:"SPDXRef-File-a",relationshipType:"CONTAINS"},{spdxElementId:"SPDXRef-DOCUMENT",relatedSpdxElement:"SPDXRef-Package-a",relationshipType:"DESCRIBES"},{spdxElementId:"SPDXRef-Package-a",relatedSpdxElement:"SPDXRef-Package-b",relationshipType:"DEPENDS_ON"}]}' > "$scratch/input.json"
jq -f scripts/package-sbom.jq "$scratch/input.json" > "$scratch/output.json"
jq -e '(.files|length)==0 and (.packages|map(.name))==["a","b"] and (.relationships|length)==2
    and (.packages|all(.filesAnalyzed==false and (has("hasFiles")|not) and (has("packageVerificationCode")|not)))
    and (.packages|map(.licenseDeclared))==["MIT","Apache-2.0"]' "$scratch/output.json" >/dev/null
