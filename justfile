set default-list

# pipefail, so a failing xcodebuild isn't masked by a successful `| xcbeautify`.
set shell := ["bash", "-euo", "pipefail", "-c"]

# Under `.build/`, which SwiftFormat and SwiftLint skip, so they never walk the dependency sources.
derived_data := ".build/xcode"
destination := "platform=macOS,arch=arm64"
# Keep in step with Tuist.swift: both build only what the committed Package.resolved pins.
package_flags := "-derivedDataPath " + derived_data + " -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile"
scheme := "SimpleDictation"
# Repo-scoped, so checkouts of sibling repos on other config revisions never overwrite it mid-commit.
swiftformat_base := "/tmp/swiftformat-base-SimpleDictation"
swiftformat_url := "https://raw.githubusercontent.com/brzzdev/Configs/main/Swift/swiftformat"
swiftpm_scratch := ".build"
workspace := scheme + ".xcworkspace"

# Generate the Xcode project from Project.swift
generate:
	tuist generate --no-open 2>&1 | Tools/strict-log.awk
	@# Tuist leaves unchanged files alone, so the workspace's own date can't say when it was generated.
	@touch {{ workspace }}

# Generate when the workspace is missing or older than anything Tuist reads
[private]
ensure-generated:
	[ -d {{ workspace }} ] && [ -z "$(find AppHost Package.resolved Package.swift Project.swift Tuist Tuist.swift *.xctestplan -newer {{ workspace }})" ] || just generate

# Fetch every package the checks, the build, and the tests need
resolve-packages:
	swift package --force-resolved-versions resolve 2>&1 | Tools/strict-log.awk
	just generate

# Build the app, regenerating first so a changed signing team applies
build: generate
	just xcodebuild-strict build

# Build the app, and run the test plan (all package test targets)
test: ensure-generated
	just xcodebuild-strict CODE_SIGNING_ALLOWED=NO test

# Drop `LM_SKIP_METADATA_EXTRACTION` when adding an App Intent, or the system never sees it.
[positional-arguments]
[private]
xcodebuild-strict *args:
	xcodebuild -workspace {{ workspace }} -scheme {{ scheme }} -destination '{{ destination }}' \
		{{ package_flags }} LM_SKIP_METADATA_EXTRACTION=YES "$@" 2>&1 \
		| Tools/strict-log.awk | xcbeautify --quiet --is-ci

# Build, sign, install, and open the app in /Applications
install: generate
	#!/usr/bin/env bash
	set -euo pipefail

	: "${TUIST_DEVELOPMENT_TEAM:?set it to the signing team}"
	just xcodebuild-strict -configuration Release build

	app="{{ derived_data }}/Build/Products/Release/{{ scheme }}.app"
	dest="/Applications/{{ scheme }}.app"
	codesign --verify --strict "$app"

	if pgrep -xq {{ scheme }}; then
		osascript -e 'tell application "{{ scheme }}" to quit'
		for _ in {1..50}; do
			pgrep -xq {{ scheme }} || break
			sleep 0.1
		done
		if pgrep -xq {{ scheme }}; then
			echo "{{ scheme }} is still running: quit it and run this again" >&2
			exit 1
		fi
	fi

	rm -rf "$dest"
	ditto "$app" "$dest"
	open "$dest"

# Fetched every run, so format always reads the Configs revision lint does.
[private]
fetch-swiftformat-config:
	#!/usr/bin/env bash
	set -euo pipefail

	# Per-invocation and renamed into place, so concurrent hooks never read a half-written config.
	tmp="$(mktemp {{ swiftformat_base }}.XXXXXX)"
	trap 'rm -f "$tmp"' EXIT

	if curl -fsSL --retry 1 --max-time 5 -o "$tmp" {{ swiftformat_url }}; then
		mv "$tmp" {{ swiftformat_base }}
		exit 0
	else
		status=$?
	fi

	# curl's exit statuses for a network failure, as opposed to a bad URL or response.
	case "$status" in
	5 | 6 | 7 | 16 | 18 | 28 | 35 | 52 | 55 | 56 | 60 | 92) ;;
	*)
		echo "error: fetching {{ swiftformat_url }} failed with curl exit $status." >&2
		exit 1
		;;
	esac

	if [ ! -f {{ swiftformat_base }} ]; then
		echo "error: cannot reach {{ swiftformat_url }} and no cached config at {{ swiftformat_base }}." >&2
		exit 1
	fi

	echo "warning: cannot reach {{ swiftformat_url }}; formatting with the cached config at {{ swiftformat_base }}, which may be stale." >&2

# Format code with SwiftFormat
format: fetch-swiftformat-config
	swiftformat . --base-config {{ swiftformat_base }}

# Format the staged Swift hunks
[private]
format-staged: fetch-swiftformat-config
	git-format-staged \
		--formatter "swiftformat stdin --stdinpath '{}' --base-config {{ swiftformat_base }}" \
		"*.swift"

# Check formatting, then run SwiftLint
lint: fetch-swiftformat-config
	swiftformat --lint . --base-config {{ swiftformat_base }} 2>&1 | Tools/strict-log.awk
	@# An explicit `--config` makes a failed `parent_config` fetch fatal instead of a silent fallback.
	swiftlint --strict --config .swiftlint.yml 2>&1 | Tools/strict-log.awk

# Check the module layers and the package pins
check:
	Tools/check-module-graph.sh
	Tools/check-package-pins.sh {{ swiftpm_scratch }}

# Run everything CI checks and lints on the staged content
[private]
check-staged:
	#!/usr/bin/env bash
	set -euo pipefail

	staged="$(mktemp -d)"
	trap 'rm -rf "$staged"' EXIT
	git checkout-index --all --prefix="$staged/"
	# Git points these at the commit's index, which SwiftPM's own `git` would then overwrite.
	unset $(git rev-parse --local-env-vars)
	# Shared, so an offline commit can lint with the cached config.
	mkdir -p .swiftlint
	ln -s "$PWD/.swiftlint" "$staged/.swiftlint"
	just --justfile "$staged/justfile" --set swiftpm_scratch "$PWD/{{ swiftpm_scratch }}" check
	just --justfile "$staged/justfile" lint

# Install developer tools and the git hooks
tools:
	mise install
	lefthook install

# Remove every build product and package checkout
clean:
	rm -rf .build
