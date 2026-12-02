ARG KALI_IMAGE=docker.io/kalilinux/kali-rolling:latest
ARG ASRC_PROFILE=core
FROM ${KALI_IMAGE} AS core-packages
COPY scripts/install-component.sh /usr/local/lib/asrc/install-component.sh
COPY profiles/core.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh core && useradd --create-home --uid 1000 --shell /usr/sbin/nologin asrc

FROM core-packages AS web-packages
COPY profiles/web.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh web

FROM web-packages AS browser-packages
COPY profiles/browser.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh browser

FROM core-packages AS forensics-packages
COPY profiles/forensics.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh forensics

FROM browser-packages AS full-packages
COPY profiles/forensics.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh forensics
COPY profiles/full.packages /usr/local/share/asrc/build-packages
RUN sh /usr/local/lib/asrc/install-component.sh full

FROM ${ASRC_PROFILE}-packages AS runtime

ARG ASRC_PROFILE=core
ARG ASRC_EXTRA_PACKAGES=""
ARG ASRC_SOURCE_REVISION=unknown
ARG ASRC_CONTRACT_HASH=unknown
ARG KALI_IMAGE
LABEL org.opencontainers.image.title="Agent Security Runtime Container" \
      org.opencontainers.image.description="Minimal Kali-based CLI runtime for AI security agents" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/hayaenfj/ASRC" \
      org.opencontainers.image.revision="${ASRC_SOURCE_REVISION}" \
      io.asrc.profile="${ASRC_PROFILE}"

COPY profiles/ /usr/local/share/asrc/profiles/
COPY scripts/asrc-entrypoint /usr/local/bin/asrc-entrypoint
COPY scripts/asrc-info /usr/local/bin/asrc-info

RUN set -eu; \
    for package in $ASRC_EXTRA_PACKAGES; do \
      printf '%s\n' "$package" | grep -Eq '^[a-z0-9][a-z0-9+.-]*$' || { echo "invalid package: $package" >&2; exit 2; }; \
    done; \
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d; \
    chmod 0755 /usr/sbin/policy-rc.d /usr/local/bin/asrc-entrypoint /usr/local/bin/asrc-info; \
    if [ -n "$ASRC_EXTRA_PACKAGES" ]; then \
      printf '%s\n' $ASRC_EXTRA_PACKAGES > /usr/local/share/asrc/build-packages; \
      sh /usr/local/lib/asrc/install-component.sh custom; \
    fi; \
    printf '%s\n' "$ASRC_PROFILE" > /usr/local/share/asrc/profile; \
    jq -n --arg profile "$ASRC_PROFILE" --arg revision "$ASRC_SOURCE_REVISION" \
      --arg contract "$ASRC_CONTRACT_HASH" --arg base "$KALI_IMAGE" --arg architecture "$(dpkg --print-architecture)" \
      --arg packages "$(sha256sum /usr/local/share/asrc/packages.tsv | cut -d ' ' -f 1)" \
      --arg extras "$ASRC_EXTRA_PACKAGES" \
      '{schema_version:1,profile:$profile,source_revision:$revision,contract_hash:$contract,base:$base,architecture:$architecture,packages_sha256:$packages,extras:($extras|split(" ")|map(select(length>0))|sort|unique),variant:(if $extras=="" then "standard" else "custom" end),external_digest_authoritative:true}' \
      > /usr/local/share/asrc/identity.json

USER 1000:1000
ENV HOME=/tmp/asrc \
    XDG_CACHE_HOME=/tmp/asrc/.cache \
    XDG_CONFIG_HOME=/tmp/asrc/.config
WORKDIR /work
ENTRYPOINT ["/usr/local/bin/asrc-entrypoint"]
CMD []
