#!/usr/bin/env bash
# Fails when Package.resolved no longer matches Package.swift.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch="${1:-.build}"

# Uncached, since SwiftPM reports a cached manifest's warnings only once.
graph="$(
	{
		swift package --manifest-cache none --scratch-path "$scratch" --force-resolved-versions \
			show-dependencies --format json 2>&1 >&3 | Tools/strict-log.awk >&2
	} 3>&1
)"

# SwiftPM accepts a pin that is missing or left over, so compare the packages themselves.
if ! diff \
	<(jq -r '[.dependencies[] | recurse(.dependencies[]) | .identity] | unique[]' <<<"$graph") \
	<(jq -r '[.pins[].identity] | unique[]' Package.resolved) >&2; then
	echo "Package.resolved is stale: run \`swift package resolve\`, delete any leftover pin, and commit it." >&2
	exit 1
fi

echo "package pins: ok"
