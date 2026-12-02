#!/bin/sh
set -eu
. /probes/server.sh
echo 'web: curl' >&2
curl --noproxy '*' --max-time 5 --silent --fail http://127.0.0.1:8765/ | grep -qx ASRC-CONFORMANCE
echo 'web: httpx' >&2
timeout --kill-after=5s 20s httpx-toolkit -u http://127.0.0.1:8765/ -silent -duc -nc -sc > /work/httpx.txt
grep -Fq '[200]' /work/httpx.txt
echo 'web: nmap' >&2
nmap -sT -Pn -n -p 8765 -oX /work/nmap.xml 127.0.0.1 >/dev/null
python3 /probes/port-open.py /work/nmap.xml
printf 'index.html\nabsent\n' > /work/words.txt
echo 'web: ffuf' >&2
timeout --kill-after=5s 20s ffuf -u http://127.0.0.1:8765/FUZZ -w /work/words.txt -mc 200 -t 1 -noninteractive -of json -o /work/ffuf.json >/dev/null 2>&1
jq -e '.results | any(.input.FUZZ == "index.html" and .status == 200)' /work/ffuf.json >/dev/null
echo 'web: nuclei' >&2
timeout --kill-after=5s 30s nuclei -u http://127.0.0.1:8765/ -t /probes/nuclei.yaml -duc -ni -no-stdin -nc -jsonl -timeout 5 -retries 0 > /work/nuclei.jsonl
echo 'web: nuclei finished' >&2
jq -e 'select(."template-id" == "asrc-local-marker")' /work/nuclei.jsonl >/dev/null
