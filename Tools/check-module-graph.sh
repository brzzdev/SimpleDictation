#!/usr/bin/env bash
# Fails when a module depends on the wrong layer, or the test plan misses a test target.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

violations="$(swift package --manifest-cache local dump-package | jq -r --slurpfile plan SimpleDictation.xctestplan '
	def layer:
		if .type == "test" then "test"
		elif (.name | IN("Models", "Preferences", "Rules")) then "base"
		elif .name == "App" then "app"
		elif .name == "AppFeature" then "root"
		elif (.name | endswith("Client")) then "client"
		elif (.name | endswith("Feature")) then "feature"
		else "unclassified"
		end;

	# What each layer may depend on.
	{
		app: ["base", "client", "feature", "root"],
		base: ["base"],
		client: ["base"],
		feature: ["base", "client"],
		root: ["base", "client", "feature"],
		test: ["app", "base", "client", "feature", "root"],
		unclassified: [],
	} as $allowed
	| [.targets[] | {
		name,
		layer: layer,
		locals: [.dependencies[] | (.byName // .target // empty)[0]],
	}] as $targets
	| ($targets | map({key: .name, value: .layer}) | from_entries) as $layers
	| ($targets | map(select(.layer == "test") | .name)) as $tests
	| ($plan[0].testTargets | map(.target.name)) as $planned
	| (
		($targets[] | select(.layer == "unclassified")
			| "\(.name) fits no layer: name it *Client or *Feature, or add it to the base layer in Tools/check-module-graph.sh"),
		($targets[] | . as $target | .locals[]
			| select($layers[.] | IN($allowed[$target.layer][]) | not)
			| "\($target.name) (\($target.layer)) depends on \(.) (\($layers[.]))"),
		(($tests - $planned)[] | "\(.) is missing from SimpleDictation.xctestplan"),
		(($planned - $tests)[] | "SimpleDictation.xctestplan runs \(.), which is not a test target")
	)
')"

if [ -n "$violations" ]; then
	printf '%s\n' "$violations" >&2
	exit 1
fi

echo "module graph: ok"
