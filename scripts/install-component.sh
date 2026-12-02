#!/bin/sh
set -eu
component=$1
mkdir -p /usr/local/share/asrc/repository
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod 0755 /usr/sbin/policy-rc.d
apt-get update
find /var/lib/apt/lists -maxdepth 1 -type f ! -name lock -exec sha256sum {} + \
 | sed 's@/var/lib/apt/lists/@@' | LC_ALL=C sort > "/usr/local/share/asrc/repository/$component.sha256"
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $(cat /usr/local/share/asrc/build-packages)
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/*
find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -exec chmod a-s {} +
getcap -r / 2>/dev/null | cut -d ' ' -f 1 | xargs -r -n 1 setcap -r
dpkg-query -W -f='${binary:Package}\t${Version}\n' | LC_ALL=C sort > /usr/local/share/asrc/packages.tsv
