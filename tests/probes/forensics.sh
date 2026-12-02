#!/bin/sh
set -eu
python3 /probes/fixtures.py
mmls /work/disk.img > /work/partitions.txt
grep -q '0000000001' /work/partitions.txt
fls -o 1 /work/disk.img | grep -q MARKER.TXT
printf '%s\n' 'rule asrc_fixture { strings: $marker = "ASRC-CONFORMANCE" condition: $marker }' > /work/fixture.yar
yara /work/fixture.yar /work/marker.txt | grep -q '^asrc_fixture '
sqlite3 /work/fixture.db "create table evidence(value text); insert into evidence values('ASRC-CONFORMANCE');"
test "$(sqlite3 -readonly /work/fixture.db 'select value from evidence;')" = ASRC-CONFORMANCE
tshark -r /work/sample.pcap -T fields -e ip.src 2>/dev/null | grep -qx 192.0.2.1
tcpdump -nn -r /work/sample.pcap 2>/dev/null | grep -Fq 192.0.2.1
exiftool -s -FileType /work/pixel.png | grep -q PNG
