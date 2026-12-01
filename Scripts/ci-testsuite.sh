#!/bin/bash
set -euo pipefail

mode=$1
suite=$2
scheme=UnrarKit
workspace=UnrarKit.xcworkspace
target='UnrarKit Tests'
case "$suite" in
    macOS) destination='platform=macOS,arch=arm64' ;;
    iOS) destination=${IOS_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 18 Pro,OS=latest} ;;
    *) echo "Unknown suite: $suite" >&2; exit 2 ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

case "$mode" in
    discover)
        # Ask Xcode which tests this scheme actually includes on this platform.
        Scripts/ci-analyze.sh -scheme "$scheme" -destination "$destination" \
            -quiet test -enumerate-tests -test-enumeration-style flat \
            -test-enumeration-format text -test-enumeration-output-path "$work/tests" >&2
        awk -F/ -v target="$target" '
            {sub(/^[[:space:]]+/, "", $1)}
            $1 == target && NF == 3 {print $2; found=1}
            END {
                if (!found) {
                    print "No XCTest classes found for " target > "/dev/stderr"
                    exit 1
                }
            }' "$work/tests" | sort -u
        ;;
    run)
        junit=$3
        filters=()
        while IFS= read -r class || [[ -n "$class" ]]; do
            [[ -z "$class" ]] || filters+=("-only-testing:$target/$class")
        done
        # An unfiltered xcodebuild would run every test on an empty shard.
        if (( ${#filters[@]} == 0 )); then
            printf '<testsuites tests="0"/>\n' > "$junit"
            exit 0
        fi

        status=0
        xcodebuild -workspace "$workspace" -scheme "$scheme" -configuration Release \
            -destination "$destination" -resultBundlePath "$work/Test.xcresult" \
            test-without-building "${filters[@]}" || status=$?
        xcresultparser -o junit "$work/Test.xcresult" > "$junit"
        exit "$status"
        ;;
    *) echo "Unknown testsuite command: $mode" >&2; exit 2 ;;
esac
