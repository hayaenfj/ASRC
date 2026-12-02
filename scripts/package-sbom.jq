(.files // [] | map({key:.SPDXID,value:true}) | from_entries) as $files
| .documentNamespace += "-asrc-packages-v1"
| .creationInfo.creators += ["Tool: ASRC-package-view-v1"]
| .files = []
| .packages |= map(.filesAnalyzed = false | del(.hasFiles, .packageVerificationCode))
| .relationships |= map(select((($files[.spdxElementId] // false) | not) and (($files[.relatedSpdxElement] // false) | not)))
