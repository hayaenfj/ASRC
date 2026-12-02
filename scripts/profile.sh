#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
awk -F '\t' -v selected="${1:-}" '
 NR==1 { if ($0 != "profile\tparent\tcomponents") exit 2; next }
 NF!=3 || $1 !~ /^(core|web|browser|forensics|full)$/ || seen[$1]++ { bad=1; next }
 { parent[$1]=$2; components[$1]=$3; count++ }
 function visit(p, depth, n,a,i) {
   if (depth>5 || !(p in parent)) { bad=1; return }
   if (parent[p]!="-") visit(parent[p],depth+1)
   n=split(components[p],a,",")
   for(i=1;i<=n;i++) {
     if(a[i] !~ /^(core|web|browser|forensics|full)$/ || emitted[a[i]]++) bad=1
     output=output (output ? " " : "") a[i]
   }
 }
 END { if(count!=5 || !(selected in parent)) exit 2; visit(selected,0); if(bad) exit 2; print output }
' "$root/profiles/profiles.tsv"
