#!/bin/bash
set -eu

carthage version
repo=$(git rev-parse --show-toplevel)
commit=$(git rev-parse HEAD)
archive=${1:-}
configuration=Debug
if [[ -n "$archive" ]]; then
    configuration=Release
    [[ "$archive" = /* ]] || archive="$PWD/$archive"
fi
validation_dir=$(mktemp -d "${TMPDIR:-/tmp}/unrarkit-carthage.XXXXXX")
trap 'rm -rf "$validation_dir"' EXIT
cd "$validation_dir"

# Consume the checkout as a dependency, including the merge commit on pull requests.
printf 'git "%s" "%s"\n' "$repo" "$commit" > Cartfile
carthage bootstrap --use-xcframeworks --no-use-binaries --configuration "$configuration" --verbose

framework=Carthage/Build/UnrarKit.xcframework
for slice in macos-arm64_x86_64 ios-arm64 ios-arm64_x86_64-simulator; do
    if [[ ! -f "$framework/$slice/UnrarKit.framework/UnrarKit" ]]; then
        echo "Missing $slice in $framework" >&2
        exit 1
    fi
done

if [[ -n "$archive" ]]; then
    ditto --norsrc -c -k --keepParent "$framework" UnrarKit.xcframework.zip
    unzip -uo -qq UnrarKit.xcframework.zip -d extracted
    codesign --verify --strict extracted/UnrarKit.xcframework/ios-arm64_x86_64-simulator/UnrarKit.framework
    mv UnrarKit.xcframework.zip "$archive"
fi
