#!/usr/bin/awk -f
# Passes a build log through, then fails if it held any warning.
# A dependency's diagnostics lose the source they quote, since TCA 2 is private and CI logs aren't.

function collectWarning() {
	if (tolower($0) ~ /warning: / && !seen[$0]++) {
		warnings = warnings $0 "\n"
	}
}

# Lets an offline commit lint with SwiftLint's cached config. CI has no cache, so there it's an error.
/Unable to load remote config .* Using cached version as a fallback/ { print; next }
# SwiftPM names a manifest it hasn't checked out yet `/Package.swift`.
/(\/checkouts\/.*|\/Package\.swift:[0-9]+:[0-9]+): (error|note|warning): / { collectWarning(); print; quoting = 1; next }
# A note on a declaration known only from its module, such as `Module.Type.member:3:15: note: `.
/^[A-Za-z_][A-Za-z0-9_]*\.[^ \/]*:[0-9]+:[0-9]+: / { collectWarning(); print; quoting = 1; next }
quoting && /^([[:space:]]|[0-9]+ \|)/ { next }
{ quoting = 0; collectWarning(); print }

END {
	if (warnings) {
		printf "warnings:\n%s", warnings > "/dev/stderr"
		exit 1
	}
}
