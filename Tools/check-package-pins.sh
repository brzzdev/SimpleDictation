#!/usr/bin/env bash
# Fails when Package.resolved no longer matches Package.swift.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch="${1:-.build}"

graph="$(swift package --scratch-path "$scratch" --force-resolved-versions show-dependencies --format json)"

# SwiftPM accepts a pin that is missing or left over, so compare the packages themselves.
if ! diff \
	<(jq -r '[.dependencies[] | recurse(.dependencies[]) | .identity] | unique[]' <<<"$graph") \
	<(jq -r '[.pins[].identity] | unique[]' Package.resolved) >&2; then
	echo "Package.resolved is stale: run \`swift package resolve\`, delete any leftover pin, and commit it." >&2
	exit 1
fi

echo "package pins: ok"
