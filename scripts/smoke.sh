#!/bin/sh
set -eu

image="${1:-asrc:core}"
engine="${ASRC_ENGINE:-}"
if [ -z "$engine" ]; then
    if command -v docker >/dev/null 2>&1; then engine=docker
    elif command -v podman >/dev/null 2>&1; then engine=podman
    else echo "docker or podman is required" >&2; exit 1
    fi
fi

profile="$($engine image inspect --format '{{ index .Config.Labels "io.asrc.profile" }}' "$image")"
case "$profile" in core|web|browser|forensics|full) ;; *) echo "invalid image profile: $profile" >&2; exit 1 ;; esac

required="curl jq python3 git rg wget whois telnet"
case "$profile" in
    web|browser|full) required="$required nmap nuclei httpx-toolkit subfinder katana ffuf dalfox feroxbuster gobuster sqlmap whatweb nikto testssl wpscan" ;;
esac
if [ "$profile" = browser ]; then required="$required node npm chromium-headless-shell"; fi
if [ "$profile" = forensics ]; then required="$required fls mmls ewfinfo exiftool yara bulk_extractor foremost testdisk hashdeep tshark tcpdump sqlite3 binwalk strings"; fi
if [ "$profile" = full ]; then required="$required node npm chromium-headless-shell fls mmls ewfinfo exiftool yara bulk_extractor foremost testdisk hashdeep tshark tcpdump sqlite3 binwalk strings"; fi
if [ "$profile" = full ]; then required="$required msfconsole searchsploit hydra masscan"; fi

$engine run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=64m \
    --cap-drop ALL --security-opt no-new-privileges \
    --entrypoint sh "$image" -c '
        set -eu
        [ "$(id -u)" -ne 0 ]
        [ ! -w /usr ]
        test -s /usr/local/share/asrc/packages.tsv
        test -s /usr/local/share/asrc/profile
        test -z "$(find /usr /bin /sbin -xdev -type f \( -perm -4000 -o -perm -2000 \) -print -quit 2>/dev/null)"
    '
for command in $required; do
    $engine run --rm --entrypoint sh "$image" -c "command -v '$command' >/dev/null"
done
if [ "$profile" = browser ] || [ "$profile" = full ]; then
    $engine run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=128m \
        --cap-drop ALL --cap-add SYS_CHROOT --security-opt no-new-privileges \
        --network none --entrypoint chromium-headless-shell "$image" \
        --disable-gpu --dump-dom about:blank >/dev/null 2>&1
fi
if [ "$profile" = full ]; then
    $engine run --rm --user 0:0 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=128m \
        --cap-drop ALL --cap-add NET_RAW --cap-add NET_ADMIN \
        --security-opt no-new-privileges --network none \
        --entrypoint sh "$image" -c '
            set -eu
            [ "$(id -u)" -eq 0 ]
            [ "$(awk "/^CapEff:/ { print \$2 }" /proc/self/status)" != "0000000000000000" ]
            masscan --version 2>&1 | grep -q "Masscan version"
        '
fi
$engine run --rm "$image"
