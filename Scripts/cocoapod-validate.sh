#!/bin/bash
set -eo pipefail

validation_dir=$(mktemp -d "${TMPDIR:-/tmp}/unrarkit-pod.XXXXXX")
header=Libraries/unrar/dll.hpp
backup="$validation_dir/dll.hpp"
cp -p "$header" "$backup"
trap 'cp -p "$backup" "$header" && rm -rf "$validation_dir"' EXIT

# CocoaPods evaluates a remote podspec before checking out the source.
mkdir "$validation_dir/spec"
cp UnrarKit.podspec "$validation_dir/spec"
(cd "$validation_dir/spec" && pod ipc spec UnrarKit.podspec)

# CocoaPods also compiles the vendored header as C, which requires a prototype.
sed 's/RARGetDllVersion();/RARGetDllVersion(void);/' "$backup" > "$header"

# Lint this checkout and its test spec. Filter out the library's verbose OS logging.
pod lib lint --verbose | sed -l '/xctest\[/d; /^$/d'
