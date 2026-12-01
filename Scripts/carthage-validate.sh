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
zip="$validation_dir/UnrarKit.xcframework.zip"
ditto --norsrc -c -k --keepParent "$framework" "$zip"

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
carthage update --use-xcframeworks --platform iOS,macOS
python3 "$repo/Scripts/verify-carthage-xcframework.py" "$framework"

if [[ -n "$archive" ]]; then
    unzip -q "$zip" -d extracted
    codesign --verify --strict extracted/UnrarKit.xcframework/ios-arm64_x86_64-simulator/UnrarKit.framework
    mv "$zip" "$archive"
fi
