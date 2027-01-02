#!/usr/bin/env bash
# Fails when Package.resolved no longer matches Package.swift.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch="${1:-.build}"

stale() {
	printf '%s\n' "$1" "Package.resolved is stale: run \`swift package resolve\`, delete any leftover pin, and commit it." >&2
	exit 1
}

graph="$(swift package --scratch-path "$scratch" --force-resolved-versions show-dependencies --format json)" \
	|| stale "The pins don't satisfy Package.swift."

# SwiftPM accepts a pin that is missing or left over, so compare the packages themselves.
differences="$(diff \
	<(jq -r '[.dependencies[] | recurse(.dependencies[]) | .identity] | unique[]' <<<"$graph") \
	<(jq -r '[.pins[].identity] | unique[]' Package.resolved))" \
	|| stale "$differences"

echo "package pins: ok"
