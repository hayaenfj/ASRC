ARG KALI_IMAGE=docker.io/kalilinux/kali-rolling:latest
FROM ${KALI_IMAGE}

ARG ASRC_PROFILE=core
ARG ASRC_EXTRA_PACKAGES=""
LABEL org.opencontainers.image.title="Agent Security Runtime Container" \
      org.opencontainers.image.description="Minimal Kali-based CLI runtime for AI security agents" \
      org.opencontainers.image.licenses="MIT" \
      io.asrc.profile="${ASRC_PROFILE}"

COPY profiles/ /usr/local/share/asrc/profiles/
COPY scripts/asrc-entrypoint /usr/local/bin/asrc-entrypoint
COPY scripts/asrc-info /usr/local/bin/asrc-info

RUN set -eu; \
    case "$ASRC_PROFILE" in \
      core) profile_files="core" ;; \
      web) profile_files="core web" ;; \
      browser) profile_files="core web browser" ;; \
      forensics) profile_files="core forensics" ;; \
      full) profile_files="core web browser forensics full" ;; \
      *) echo "unknown ASRC profile: $ASRC_PROFILE" >&2; exit 2 ;; \
    esac; \
    for package in $ASRC_EXTRA_PACKAGES; do \
      printf '%s\n' "$package" | grep -Eq '^[a-z0-9][a-z0-9+.-]*$' || { echo "invalid package: $package" >&2; exit 2; }; \
    done; \
    packages="$(for profile in $profile_files; do cat "/usr/local/share/asrc/profiles/$profile.packages"; done)"; \
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d; \
    chmod 0755 /usr/sbin/policy-rc.d /usr/local/bin/asrc-entrypoint /usr/local/bin/asrc-info; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $packages $ASRC_EXTRA_PACKAGES; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/*; \
    find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -exec chmod a-s {} +; \
    getcap -r / 2>/dev/null | cut -d ' ' -f 1 | xargs -r -n 1 setcap -r; \
    useradd --create-home --uid 1000 --shell /usr/sbin/nologin asrc; \
    dpkg-query -W -f='${binary:Package}\t${Version}\n' | sort > /usr/local/share/asrc/packages.tsv; \
    printf '%s\n' "$ASRC_PROFILE" > /usr/local/share/asrc/profile

USER 1000:1000
ENV HOME=/tmp/asrc \
    XDG_CACHE_HOME=/tmp/asrc/.cache \
    XDG_CONFIG_HOME=/tmp/asrc/.config
WORKDIR /work
ENTRYPOINT ["/usr/local/bin/asrc-entrypoint"]
CMD []
