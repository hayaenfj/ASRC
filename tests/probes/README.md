# Local functional probes

All inputs are generated synthetic fixtures owned by ASRC and covered by the
repository MIT license. No captured traffic, personal data, real exploit payload
or downloaded target sample is used. `fixtures.py` generates a 1.5 MB FAT12 image,
one documentation-address UDP packet (never replayed), a one-pixel PNG and a
fixed text marker. Web/SYN probes contact only 127.0.0.1 in a network-disabled
container; the server is terminated on exit. No DNS or external service is used.

Core checks JSON, text search, Git repository creation and Python hashing. Web
checks curl, httpx, Nmap TCP connect, ffuf and a local Nuclei template. Browser
checks JavaScript DOM mutation with its sandbox. Forensics checks TSK partition
and file parsing, YARA, SQLite, packet parsing and PNG metadata. Full checks
database-free Metasploit startup, installed ExploitDB/SecLists data and a bounded
SYN scan of a local fixture with only NET_RAW.

These are representative component workflows, not functional tests for every
installed tool. Remaining commands retain command-presence coverage from smoke.
No presence check should be interpreted as a complete capability guarantee.
