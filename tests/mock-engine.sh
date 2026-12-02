#!/bin/sh
set -eu
case "$1" in
    pull) printf '%s\n' "$@" > "$ASRC_TEST_LOG.pull" ;;
    image) printf '%s\n' 'docker.io/kalilinux/kali-rolling@sha256:0000000000000000000000000000000000000000000000000000000000000000' ;;
    build) printf '%s\n' "$@" > "$ASRC_TEST_LOG.build" ;;
    *) exit 2 ;;
esac
