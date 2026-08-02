.DEFAULT_GOAL := help
.PHONY: help bootstrap generate build test lint format check site release clean

help: ## Show this help
	@grep -hE '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

bootstrap: ## Install the tools MacForge builds with
	brew install xcodegen swiftlint swiftformat create-dmg

generate: ## Regenerate MacForge.xcodeproj from project.yml
	xcodegen generate

build: generate ## Debug build
	xcodebuild build -project MacForge.xcodeproj -scheme MacForge \
		-configuration Debug -destination 'platform=macOS,arch=arm64' -quiet

test: generate ## Run the test suite
	xcodebuild test -project MacForge.xcodeproj -scheme MacForge \
		-configuration Debug -destination 'platform=macOS,arch=arm64' -quiet

lint: ## Check formatting and lint rules
	swiftformat --lint .
	swiftlint lint --quiet --strict

format: ## Apply formatting and autocorrectable lint fixes
	@Scripts/format.sh

check: ## Everything CI runs
	@Scripts/check.sh

site: ## Regenerate website/features.json from docs/FEATURES.md
	@Scripts/gen-site.sh

release: ## Cut a release: make release VERSION=0.2.0
	@test -n "$(VERSION)" || { echo "Usage: make release VERSION=x.y.z"; exit 1; }
	@Scripts/release.sh "$(VERSION)"

clean: ## Remove build output
	rm -rf build dist
	xcodebuild clean -project MacForge.xcodeproj -scheme MacForge -quiet || true
