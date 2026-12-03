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
version_config="$validation_dir/Version.xcconfig"
tag=${CIRCLE_TAG:-${URK_RELEASE_TAG:-}}
python3 "$repo/Scripts/release.py" xcconfig ${tag:+"$tag"} > "$version_config"
# Use the same resolved tag as a source consumer. The expected settings above
# are for post-build verification only.
unset XCODE_XCCONFIG_FILE CIRCLE_TAG URK_RELEASE_TAG
cd "$validation_dir"

# Consume the checkout as a dependency, including the merge commit on pull requests.
printf 'git "%s" "%s"\n' "$repo" "${tag:-$commit}" > Cartfile
carthage bootstrap --use-xcframeworks --no-use-binaries --configuration "$configuration" --verbose

framework=Carthage/Build/UnrarKit.xcframework
# Carthage passes SUPPORTS_MACCATALYST=NO. Archive Catalyst from the same checkout
# and combine it with Carthage's frameworks and debug symbols for distribution.
catalyst_archive="$validation_dir/Catalyst.xcarchive"
xcodebuild archive -project "Carthage/Checkouts/$(basename "$repo" .git)/UnrarKit.xcodeproj" \
    -scheme UnrarKit -configuration "$configuration" -destination 'generic/platform=macOS,variant=Mac Catalyst' \
    -archivePath "$catalyst_archive" -derivedDataPath "$validation_dir/DerivedData" \
    SKIP_INSTALL=NO ONLY_ACTIVE_ARCH=NO

inputs=()
for slice in "$validation_dir/$framework"/*/UnrarKit.framework; do
    inputs+=(-framework "$slice")
    symbols="$(dirname "$slice")/dSYMs/UnrarKit.framework.dSYM"
    if [[ -d "$symbols" ]]; then inputs+=(-debug-symbols "$symbols"); fi
done
xcodebuild -create-xcframework "${inputs[@]}" -archive "$catalyst_archive" -framework UnrarKit.framework \
    -output "$validation_dir/UnrarKit.xcframework"

zip="$validation_dir/UnrarKit.xcframework.zip"
ditto --norsrc -c -k --keepParent UnrarKit.xcframework "$zip"

# Install the exact ZIP that would be published in a fresh binary-only consumer.
mkdir binary
cd binary
python3 - "$zip" > UnrarKit.json <<'PY'
import json
import sys
from pathlib import Path

print(json.dumps({"1.0.0": Path(sys.argv[1]).as_uri()}))
PY
echo 'binary "UnrarKit.json" == 1.0.0' > Cartfile
carthage update --use-xcframeworks --platform iOS,macOS,visionOS
python3 "$repo/Scripts/verify-carthage-xcframework.py" "$framework" "$version_config"

if [[ -n "$archive" ]]; then
    unzip -q "$zip" -d extracted
    codesign --verify --strict extracted/UnrarKit.xcframework/ios-arm64_x86_64-simulator/UnrarKit.framework
    mv "$zip" "$archive"
fi
