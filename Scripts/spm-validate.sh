#!/bin/bash

set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
visionos_destination=$(python3 "$repo_root/Scripts/visionos-test-destination.py")
revision=$(git -C "$repo_root" rev-parse HEAD)
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

# SwiftPM can clone this standalone repository even when invoked from a linked worktree.
git clone --quiet --no-checkout "$repo_root" "$work_dir/UnrarKit"
mkdir "$work_dir/Consumer"
cd "$work_dir/Consumer"
git -C "$repo_root" archive "$revision" Tests/SwiftPackageTests | tar -x

cat > Package.swift <<EOF
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v12), .iOS(.v15), .macCatalyst(.v15), .visionOS(.v1)],
    dependencies: [.package(url: "../UnrarKit", revision: "$revision")],
    targets: [
        .testTarget(
            name: "SwiftPackageTests",
            dependencies: [.product(name: "UnrarKit", package: "UnrarKit")],
            resources: [.copy("Greeting.rar")]
        )
    ]
)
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
