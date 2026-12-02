#!/bin/sh
set -eu

image="${1:-asrc:core}"
expected_profile=${2:-}
engine="${ASRC_ENGINE:-}"
if [ -z "$engine" ]; then
    if command -v docker >/dev/null 2>&1; then engine=docker
    elif command -v podman >/dev/null 2>&1; then engine=podman
    else echo "docker or podman is required" >&2; exit 1
    fi
fi

profile="$($engine image inspect --format '{{ index .Config.Labels "io.asrc.profile" }}' "$image")"
if [ -n "$expected_profile" ] && [ "$expected_profile" != "$profile" ]; then
    echo "profile mismatch: expected $expected_profile, observed $profile" >&2
    exit 1
fi
image="$($engine image inspect --format '{{.Id}}' "$image")"
architecture="$($engine image inspect --format '{{.Architecture}}' "$image")"
case "$architecture" in amd64|arm64) ;; *) echo "unsupported architecture: $architecture" >&2; exit 1 ;; esac
case "$profile" in core|web|browser|forensics|full) ;; *) echo "invalid image profile: $profile" >&2; exit 1 ;; esac

required="curl jq python3 git rg wget whois telnet"
case "$profile" in
    web|browser|full) required="$required nmap nuclei httpx-toolkit subfinder katana ffuf dalfox feroxbuster gobuster sqlmap whatweb nikto testssl wpscan" ;;
esac
if [ "$profile" = browser ]; then required="$required node npm chromium-headless-shell"; fi
if [ "$profile" = forensics ]; then required="$required fls mmls ewfinfo exiftool yara bulk_extractor foremost testdisk hashdeep tshark tcpdump sqlite3 binwalk strings"; fi
if [ "$profile" = full ]; then required="$required node npm chromium-headless-shell fls mmls ewfinfo exiftool yara bulk_extractor foremost testdisk hashdeep tshark tcpdump sqlite3 binwalk strings"; fi
if [ "$profile" = full ]; then required="$required msfconsole searchsploit hydra masscan"; fi

$engine run --rm --platform "linux/$architecture" --read-only --tmpfs /tmp:rw,noexec,nosuid,size=64m \
    --cap-drop ALL --security-opt no-new-privileges \
    --network none --entrypoint sh "$image" -c '
        set -eu
        [ "$(id -u)" -ne 0 ]
        [ ! -w /usr ]
        test -s /usr/local/share/asrc/packages.tsv
        test -s /usr/local/share/asrc/profile
        jq -e --arg profile "$1" ".profile == \$profile and .external_digest_authoritative == true" /usr/local/share/asrc/identity.json >/dev/null
        jq -e --arg architecture "$2" ".architecture == \$architecture" /usr/local/share/asrc/identity.json >/dev/null
        [ "$(dpkg --print-architecture)" = "$2" ]
        expected=$(jq -r .packages_sha256 /usr/local/share/asrc/identity.json)
        actual=$(sha256sum /usr/local/share/asrc/packages.tsv | cut -d " " -f 1)
        [ "$expected" = "$actual" ]
        grep -Eq "^NoNewPrivs:[[:space:]]+1$" /proc/self/status
        grep -Eq "^CapEff:[[:space:]]+0000000000000000$" /proc/self/status
        grep -Eq "^CapBnd:[[:space:]]+0000000000000000$" /proc/self/status
        test -z "$(find /usr /bin /sbin -xdev -type f \( -perm -4000 -o -perm -2000 \) -print -quit 2>/dev/null)"
        test -z "$(getcap -r /usr /bin /sbin 2>/dev/null)"
        shift 2
        failed=0
        for command do
            command -v "$command" >/dev/null || { echo "missing command: $command" >&2; failed=1; }
        done
        exit "$failed"
    ' sh "$profile" "$architecture" $required
if [ "$profile" = browser ] || [ "$profile" = full ]; then
    $engine run --rm --platform "linux/$architecture" --read-only --tmpfs /tmp:rw,noexec,nosuid,size=128m \
        --cap-drop ALL --cap-add SYS_CHROOT --security-opt no-new-privileges \
        --network none --entrypoint timeout "$image" \
        120s chromium-headless-shell --disable-gpu --dump-dom about:blank >/dev/null
fi
if [ "$profile" = full ]; then
    $engine run --rm --platform "linux/$architecture" --user 0:0 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=128m \
        --cap-drop ALL --cap-add NET_RAW --cap-add NET_ADMIN \
        --security-opt no-new-privileges --network none \
        --entrypoint sh "$image" -c '
            set -eu
            [ "$(id -u)" -eq 0 ]
            [ "$(awk "/^CapEff:/ { print \$2 }" /proc/self/status)" = "0000000000003000" ]
            [ "$(awk "/^CapBnd:/ { print \$2 }" /proc/self/status)" = "0000000000003000" ]
            masscan --version 2>&1 | grep -q "Masscan version"
        '
fi
$engine run --rm --platform "linux/$architecture" --network none "$image"
