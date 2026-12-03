#!/bin/bash

set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
visionos_destination=$(python3 "$repo_root/Scripts/visionos-test-destination.py")
revision=$(git -C "$repo_root" rev-parse HEAD)
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

# SwiftPM can clone this standalone repository even when invoked from a linked worktree.
tag=${CIRCLE_TAG:-${URK_RELEASE_TAG:-}}
requirement="revision: \"$revision\""
expected_release=development
expected_build=0
if [[ -n "$tag" ]]; then
    git clone --quiet --no-checkout "$repo_root" "$work_dir/UnrarKit"
    python3 "$repo_root/Scripts/release.py" xcconfig "$tag" > "$work_dir/version"
    version=$(awk '/^MARKETING_VERSION / {print $3}' "$work_dir/version")
    [[ "$tag" != *-* ]] || version="$version-${tag#*-}"
    requirement="exact: \"$version\""
    expected_release=$tag
    expected_build=$(awk '/^CURRENT_PROJECT_VERSION / {print $3}' "$work_dir/version")
else
    git clone --quiet --no-checkout --no-tags "$repo_root" "$work_dir/UnrarKit"
fi
mkdir -p "$work_dir/Consumer/Sources/VersionProbe/include"
cd "$work_dir/Consumer"
git -C "$repo_root" archive "$revision" Tests/SwiftPackageTests | tar -x

cat > Package.swift <<EOF
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v12), .iOS(.v15), .macCatalyst(.v15), .visionOS(.v1)],
    dependencies: [.package(url: "../UnrarKit", $requirement)],
    targets: [
        .target(name: "VersionProbe", dependencies: [.product(name: "UnrarKit", package: "UnrarKit")]),
        .testTarget(
            name: "SwiftPackageTests",
            dependencies: ["VersionProbe", .product(name: "UnrarKit", package: "UnrarKit")],
            resources: [.copy("Greeting.rar")]
        )
    ]
)
EOF

# Swift cannot import an unsized C array. Exercise the public header as an
# Objective-C client and assert both linked symbols in the consumer's XCTest.
cat > Sources/VersionProbe/include/VersionProbe.h <<'EOF'
const char *releaseVersionString(void);
double releaseVersionNumber(void);
EOF
cat > Sources/VersionProbe/VersionProbe.m <<'EOF'
#import "VersionProbe.h"
#import <UnrarKit/UnrarKit.h>

const char *releaseVersionString(void) {
    return (const char *)UnrarKitVersionString;
}

double releaseVersionNumber(void) {
    return UnrarKitVersionNumber;
}
EOF
cat > Tests/SwiftPackageTests/VersionTests.swift <<EOF
import VersionProbe
import XCTest

final class VersionTests: XCTestCase {
    func testLinkedVersion() {
        XCTAssertEqual(String(cString: releaseVersionString()), "$expected_release")
        XCTAssertEqual(releaseVersionNumber(), $expected_build)
    }
}
EOF

echo "Validating SwiftPM checkout at $revision"
swift test
xcodebuild -scheme Consumer-Package \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$work_dir/DerivedData" \
    build-for-testing
xcodebuild -scheme Consumer-Package \
    -destination 'platform=macOS,variant=Mac Catalyst' \
    -derivedDataPath "$work_dir/DerivedData" \
    test
xcodebuild -scheme Consumer-Package \
    -destination "$visionos_destination" \
    -derivedDataPath "$work_dir/DerivedData" \
    test
