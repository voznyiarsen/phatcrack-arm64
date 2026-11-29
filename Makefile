# Phatcrack build-from-source Makefile.
# Used by controlled-update.sh (Step 3.5: build-from-source stacks).
#
#   make check-updates   exit 0 if no upstream changes and all images exist,
#                        non-zero if a rebuild is required
#   make update          build all phatcrack:local Docker images

.PHONY: check-updates update build-api build-frontend build-agent

VERSION ?= v0.7.0
IMAGES = phatcrack-api:local phatcrack-frontend:local phatcrack-agent-server:local

check-updates:
	@# If any local image is missing, a build is required.
	@missing=0; \
	for img in $(IMAGES); do \
		if ! docker image inspect $$img >/dev/null 2>&1; then \
			echo "Missing local image $$img — build required."; missing=1; \
		fi; \
	done; \
	if [ $$missing -eq 1 ]; then exit 1; fi
	@# Fetch upstream and check for commits ahead of HEAD.
	@git remote update origin 2>/dev/null || true
	@if git log HEAD..@{u} --oneline 2>/dev/null | grep -q .; then \
		echo "Upstream commits detected — rebuild required."; \
		exit 1; \
	else \
		echo "No upstream changes — skipping rebuild."; \
		exit 0; \
	fi

update: build-api build-frontend build-agent

build-api:
	docker build \
		--build-arg PHATCRACK_VERSION=$(VERSION) \
		-f Dockerfile.api \
		-t phatcrack-api:local \
		.

build-frontend:
	docker build \
		--build-arg PHATCRACK_VERSION=$(VERSION) \
		-f Dockerfile.frontend \
		-t phatcrack-frontend:local \
		.

build-agent:
	docker build \
		--build-arg PHATCRACK_VERSION=$(VERSION) \
		-f Dockerfile.agent \
		-t phatcrack-agent-server:local \
		.
