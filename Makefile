IMAGE ?= docker.io/library/nanocode-kvm:local
TARGET ?= release
BUILDER ?= docker
OVERLAY ?= k8s/overlays/example-custom
WITH_NODE ?= 1
WITH_PYTHON ?= 1
WITH_CHROMIUM ?= 0
WITH_POSTGRES ?= 0
NANOCODE_RELEASE_TAG ?= latest
NANOCODE_GIT_REF ?=
CTR ?= k3s ctr

.PHONY: help build import deploy status verify-egress park wake shell

help:
	@echo "Targets (run build/import on the target Linux host, or push to a registry):"
	@echo "  make build          Build sandbox image (BUILDER=docker|podman|nerdctl, TARGET=release|source)"
	@echo "  make import         Import built image into containerd/k3s ($(CTR))"
	@echo "  make deploy         Apply Kustomize overlay ($(OVERLAY))"
	@echo "  make status         Check StatefulSet, Pod, PVC, tmux, and disk"
	@echo "  make verify-egress  Run egress & hardening self-test inside pod"
	@echo "  make shell          Open interactive shell in sandbox pod"
	@echo "  make park           Scale sandbox to 0 replicas (retains PVC)"
	@echo "  make wake           Scale sandbox to 1 replica and wait until Ready"

build:
	$(BUILDER) build \
	  -f docker/Dockerfile \
	  --target $(TARGET) \
	  --build-arg NANOCODE_RELEASE_TAG=$(NANOCODE_RELEASE_TAG) \
	  --build-arg NANOCODE_GIT_REF=$(NANOCODE_GIT_REF) \
	  --build-arg WITH_NODE=$(WITH_NODE) \
	  --build-arg WITH_PYTHON=$(WITH_PYTHON) \
	  --build-arg WITH_CHROMIUM=$(WITH_CHROMIUM) \
	  --build-arg WITH_POSTGRES=$(WITH_POSTGRES) \
	  -t $(IMAGE) .

import:
	$(BUILDER) save $(IMAGE) | $(CTR) images import -

deploy:
	kubectl apply -k $(OVERLAY)

status:
	./scripts/nanocode-ctl status

verify-egress:
	./scripts/nanocode-ctl verify-egress

shell:
	./scripts/nanocode-ctl shell

park:
	./scripts/nanocode-ctl park

wake:
	./scripts/nanocode-ctl wake
