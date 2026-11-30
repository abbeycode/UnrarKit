#!/bin/bash
set -eo pipefail

if [[ -n "${CIRCLE_TAG:-}" ]]; then
    UNRARKIT_VERSION=$CIRCLE_TAG
else
    git fetch --tags
    UNRARKIT_VERSION=$(git describe --tags --abbrev=0)
fi
export UNRARKIT_VERSION
echo "Using $UNRARKIT_VERSION for pod lib lint"

# CocoaPods also compiles the vendored header as C, which requires a prototype.
header=Libraries/unrar/dll.hpp
backup=$(mktemp "${TMPDIR:-/tmp}/unrarkit-dll.XXXXXX")
cp -p "$header" "$backup"
trap 'cp -p "$backup" "$header" && rm -f "$backup"' EXIT
sed 's/RARGetDllVersion();/RARGetDllVersion(void);/' "$backup" > "$header"

# Lint this checkout and its test spec. Filter out the library's verbose OS logging.
pod lib lint --verbose | sed -l '/xctest\[/d; /^$/d'
