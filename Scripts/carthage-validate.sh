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
build_flags=(--use-xcframeworks --configuration "$configuration" --verbose)
xcode_major=$(xcodebuild -version | awk '/^Xcode / { print int($2) }')
if (( xcode_major >= 26 )); then
    # Carthage selects iOS twice for multiplatform schemes on Xcode 26 and later.
    # https://github.com/Carthage/Carthage/issues/3399
    carthage bootstrap "${build_flags[@]}" --platform iOS
    if [[ -n "${XCODE_XCCONFIG_FILE:-}" ]]; then
        printf '#include "%s"\n' "$XCODE_XCCONFIG_FILE" > macos.xcconfig
    fi
    echo 'SUPPORTED_PLATFORMS = macosx' >> macos.xcconfig
    XCODE_XCCONFIG_FILE="$PWD/macos.xcconfig" carthage build "${build_flags[@]}" --platform macOS
else
    carthage bootstrap "${build_flags[@]}"
fi

framework=Carthage/Build/UnrarKit.xcframework
for slice in macos-arm64_x86_64 ios-arm64 ios-arm64_x86_64-simulator; do
    if [[ ! -f "$framework/$slice/UnrarKit.framework/UnrarKit" ]]; then
        echo "Missing $slice in $framework" >&2
        exit 1
    fi
done

if [[ -n "$archive" ]]; then
    ditto -c -k --keepParent "$framework" UnrarKit.xcframework.zip
    unzip -tq UnrarKit.xcframework.zip
    mv UnrarKit.xcframework.zip "$archive"
fi
