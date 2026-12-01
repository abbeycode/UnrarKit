#!/bin/bash
# Build the release XCFramework from the checkout and package the validated slices.
exec "$(dirname "$0")/carthage-validate.sh" "${1:-$PWD/UnrarKit.xcframework.zip}"
