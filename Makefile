# Makefile
IMAGE := jekyll-image-hfgudeart
MOUNT := /workspace

# Define Ruby version by reading .ruby-version file, ignoring comments/whitespace
RUBY_VERSION := $(shell grep -v '^\#' .ruby-version)

# Define Bundler version directly in the Makefile
BUNDLER_VERSION := 2.6.8

# Define base image using the determined Ruby version
BASE_RUBY_IMAGE := ruby:$(RUBY_VERSION)

# Get the current user's UID and GID to run Docker commands as the host user.
# This prevents Docker from creating files (e.g., _site, coverage) as root.
# We also set HOME=/tmp to give the user a writable home directory inside the
# container, which prevents certain permission errors with Jekyll and Bundler.
USER_ID := $(shell id -u)
GROUP_ID := $(shell id -g)
DOCKER_RUN_OPTS := --user $(USER_ID):$(GROUP_ID) -e HOME=/tmp

# Define reusable Docker run command to reduce boilerplate
DOCKER_RUN := docker run --rm $(DOCKER_RUN_OPTS) -v $(PWD):$(MOUNT) -w $(MOUNT) $(IMAGE)

# Tier 1: Daily drivers
.PHONY: serve build clean debug

# Tier 2: Command variants
.PHONY: serve-drafts serve-profile

# Tier 3: Domain operations
.PHONY: image-build image-rebuild deps-lock validate hooks-install check-images check-links

# Internal targets
.PHONY: all

# Tier 4: Backward compatibility aliases
.PHONY: image refresh lock drafts profile install-hook

all: serve

# Install pre-commit hook (symlinks version-controlled script).
hooks-install: _scripts/pre-commit-hook.sh
	@echo "Installing pre-commit hook..."
	@ln -sf ../../_scripts/pre-commit-hook.sh .git/hooks/pre-commit
	@echo "Pre-commit hook installed."

# Check the built site with html-proofer: internal links, images and alt
# text, scripts, favicon, Open Graph tags, share images (og:image and
# twitter:image name a built file), and the heading outline (one <h1>
# first, no skipped levels). External links are not fetched.
check-links: build
	@echo "Checking generated site for broken links and HTML issues..."
	@$(DOCKER_RUN) bundle exec ruby _bin/check_links.rb

# Measure every image slot in headless Chromium at each breakpoint and at
# 1x, 2x, and 3x. Fails when a srcset image's sizes or delivered width does
# not fit its slot, or a page's Largest Contentful Paint image is lazy.
# Runs on the host through uv.
check-images: build
	@echo "Measuring image slots in headless Chromium..."
	@cd _scripts && uv run --group browser playwright install --only-shell chromium
	@cd _scripts && uv run --group browser python ci/check_image_sizes.py ../_site

# Run gallery validation manually
validate:
	@python3 _scripts/validate_galleries.py --check-tags --check-membership

# Manual target to update Gemfile.lock using the correct base Docker image and Bundler version.
# Uses 'bundle lock --update --normalize-platforms' to regenerate the lockfile.
deps-lock: .ruby-version # Dependency on .ruby-version
	@echo "Updating and normalizing Gemfile.lock using Docker ($(BASE_RUBY_IMAGE) with Bundler $(BUNDLER_VERSION))..."
	@echo "Running 'bundle lock --update --normalize-platforms' inside container..."
	@docker run --rm \
		$(DOCKER_RUN_OPTS) \
		-v $(PWD):$(MOUNT) \
		-w $(MOUNT) \
		$(BASE_RUBY_IMAGE) \
		/bin/bash -c "echo 'Installing Bundler $(BUNDLER_VERSION)...' && \
		              gem install bundler -v $(BUNDLER_VERSION) --no-document && \
		              echo 'Running bundle lock --update --normalize-platforms...' && \
		              bundle lock --update --normalize-platforms"
	@echo "Gemfile.lock updated and normalized successfully. Please commit Gemfile, Gemfile.lock, and .ruby-version."

# Guard: fail early with a helpful message if Gemfile.lock is missing.
Gemfile.lock:
	@echo "Error: Gemfile.lock not found. Run 'make deps-lock' first." >&2
	@exit 1

# Build the Docker image using '.' as build context.
# Pass the Ruby and Bundler versions as build arguments.
image-build: Dockerfile Gemfile Gemfile.lock .ruby-version
	@echo "Building Docker image $(IMAGE) using Ruby $(RUBY_VERSION) and Bundler $(BUNDLER_VERSION)..."
	@if [ ! -f .dockerignore ]; then \
		echo "Warning: .dockerignore file not found. Build context might be large or include unwanted files."; \
	fi
	@docker build \
	    --build-arg RUBY_VERSION=$(RUBY_VERSION) \
	    --build-arg BUNDLER_VERSION=$(BUNDLER_VERSION) \
	    . -f Dockerfile -t $(IMAGE)

# Rebuild the Docker image without cache.
image-rebuild: Dockerfile Gemfile Gemfile.lock .ruby-version
	@echo "Rebuilding Docker image $(IMAGE) with --no-cache using Ruby $(RUBY_VERSION) and Bundler $(BUNDLER_VERSION)..."
	@if [ ! -f .dockerignore ]; then \
		echo "Warning: .dockerignore file not found. Build context might be large or include unwanted files."; \
	fi
	@docker build \
	    --build-arg RUBY_VERSION=$(RUBY_VERSION) \
	    --build-arg BUNDLER_VERSION=$(BUNDLER_VERSION) \
	    --no-cache . -f Dockerfile -t $(IMAGE)

# Clean out _site and other caches. Requires the image to exist.
# `jekyll clean` would delete all of .jekyll-cache, including the WebP
# derivatives in .jekyll-cache/image-derivatives that take about ten minutes
# to re-encode, so everything else is removed by hand.
clean: image-build
	@echo "Cleaning Jekyll build artifacts (keeping image derivatives)..."
	@$(DOCKER_RUN) bash -c 'rm -rf _site .jekyll-metadata .sass-cache && \
		if [ -d .jekyll-cache ]; then \
			find .jekyll-cache -mindepth 1 -maxdepth 1 ! -name image-derivatives -exec rm -rf {} +; \
		fi'

# Build the site for production. Depends on image-build and clean.
build: image-build clean
	@echo "Building site for production..."
	@docker run --rm $(DOCKER_RUN_OPTS) -v $(PWD):$(MOUNT) -w $(MOUNT) -e JEKYLL_ENV=production $(IMAGE) bundle exec jekyll build

# Profile the site build. Depends on image-build and clean.
serve-profile: image-build clean
	@echo "Profiling Jekyll build..."
	@echo "Output will be in '_site' and Liquid profiles in '_profile/'."
	@$(DOCKER_RUN) bundle exec jekyll build --profile

# Serves the site for local development, with live reloading.
# This target contains the solution to the '0.0.0.0' URL issue in browsers.
serve: image-build clean
	@echo "Serving site at http://localhost:4000..."
	@docker run --rm $(DOCKER_RUN_OPTS) -v $(PWD):$(MOUNT) -w $(MOUNT) -p 4000:4000 -p 35729:35729 -e JEKYLL_ENV=docker $(IMAGE) \
		bundle exec jekyll serve --config _config.yml,_config_docker.yml --watch --incremental --livereload
#
# WHY THIS COMMAND IS STRUCTURED THIS WAY:
#
# We DO NOT set `--host 0.0.0.0` here on the command line. The reason is
# critical: the `--host` flag has the highest precedence and forces Jekyll to
# automatically set `site.url` to "http://0.0.0.0:4000", which completely
# ignores any `url` setting from our config files. Modern browsers block
# 0.0.0.0 for security, and so this would prevent local builds from rendering
# correctly.
#
# Instead, we delegate all configuration to the files loaded via `--config`.
# The `_config_docker.yml` file is responsible for two things:
#   1. `host: 0.0.0.0`: Makes the server accessible to Docker.
#   2. `url: ""`:       Generates browser-friendly relative links.
#
# The `-e JEKYLL_ENV=docker` flag helps ensure this file-based configuration is
# properly loaded and respected by the Jekyll `serve` command.

# Serve the site with drafts. Depends on image-build and clean.
# Uses same logic to avoid 0.0.0.0 bug as serve
serve-drafts: image-build clean
	@echo "Serving site with drafts at http://localhost:4000..."
	@docker run --rm $(DOCKER_RUN_OPTS) -v $(PWD):$(MOUNT) -w $(MOUNT) -p 4000:4000 -p 35729:35729 -e JEKYLL_ENV=docker $(IMAGE) \
		bundle exec jekyll serve --config _config.yml,_config_docker.yml --drafts --future --watch --incremental --livereload

# Interactive session within the image. Depends on image-build existing.
debug: image-build
	@echo "Starting interactive debug session in container..."
	@docker run -it $(DOCKER_RUN_OPTS) -p 4000:4000 -v $(PWD):$(MOUNT) -w $(MOUNT) $(IMAGE) /bin/bash

# --- Tier 4: Backward Compatibility Aliases ---
# These aliases maintain backward compatibility for muscle memory.
# All aliases point to the new hybrid-named targets.

image: image-build
refresh: image-rebuild
lock: deps-lock
drafts: serve-drafts
profile: serve-profile
install-hook: hooks-install
