#!/bin/sh
set -eu
msfconsole -q -n -x 'version; exit -y' > /work/metasploit.txt 2>&1
grep -q 'Framework:' /work/metasploit.txt
searchsploit -j OpenSSH > /work/exploits.json
jq -e '.RESULTS_EXPLOIT | length > 0' /work/exploits.json >/dev/null
test -s /usr/share/seclists/Discovery/Web-Content/common.txt
. /probes/server.sh
nmap -sS -Pn -n -p 8765 -oX /work/raw.xml 127.0.0.1 >/dev/null
python3 /probes/port-open.py /work/raw.xml
