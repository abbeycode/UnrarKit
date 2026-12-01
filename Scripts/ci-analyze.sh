#!/bin/bash
# Make Clang fail the analysis action on a finding, including in the example project.
exec xcodebuild -workspace UnrarKit.xcworkspace -configuration Release analyze "$@" \
    'CLANG_ANALYZER_OTHER_FLAGS=$(inherited) -analyzer-werror'
