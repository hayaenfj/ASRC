ENGINE ?= $(if $(ASRC_ENGINE),$(ASRC_ENGINE),$(shell if command -v docker >/dev/null 2>&1; then echo docker; else echo podman; fi))

.PHONY: help check build-core build-web build-browser build-forensics build-full smoke-core smoke-web smoke-browser smoke-forensics smoke-full

help:
	@echo 'make check       validate scripts and profiles'
	@echo 'make build-web   build the default web inspection image'
	@echo 'make smoke-web   verify the built image as a non-root runtime'
	@echo 'make build-browser build web inspection plus headless Chromium'
	@echo 'make build-forensics build the offline evidence-analysis image'
	@echo 'make build-full  build the opt-in offensive validation image'

check:
	sh -n scripts/*.sh
	sh -n tests/*.sh
	sh -n tests/probes/*.sh
	sh tests/test-profiles.sh
	sh tests/test-sbom.sh
	sh tests/test-release-notes.sh
	@for profile in profiles/*.packages; do \
		test -s "$$profile"; \
		awk 'NF != 1 || $$0 !~ /^[a-z0-9][a-z0-9+.-]*$$/ { print FILENAME ":" FNR ": invalid package"; bad=1 } END { exit bad }' "$$profile"; \
	done

build-core: check
	ASRC_ENGINE=$(ENGINE) scripts/build.sh --profile core

build-web: check
	ASRC_ENGINE=$(ENGINE) scripts/build.sh --profile web

build-browser: check
	ASRC_ENGINE=$(ENGINE) scripts/build.sh --profile browser

build-forensics: check
	ASRC_ENGINE=$(ENGINE) scripts/build.sh --profile forensics

build-full: check
	ASRC_ENGINE=$(ENGINE) scripts/build.sh --profile full

smoke-core:
	ASRC_ENGINE=$(ENGINE) scripts/smoke.sh asrc:core

smoke-web:
	ASRC_ENGINE=$(ENGINE) scripts/smoke.sh asrc:web

smoke-browser:
	ASRC_ENGINE=$(ENGINE) scripts/smoke.sh asrc:browser

smoke-forensics:
	ASRC_ENGINE=$(ENGINE) scripts/smoke.sh asrc:forensics

smoke-full:
	ASRC_ENGINE=$(ENGINE) scripts/smoke.sh asrc:full

.PHONY: conformance-core conformance-web conformance-browser conformance-forensics conformance-full
conformance-core conformance-web conformance-browser conformance-forensics conformance-full:
	ASRC_ENGINE=$(ENGINE) scripts/conformance.sh asrc:$(patsubst conformance-%,%,$@)
