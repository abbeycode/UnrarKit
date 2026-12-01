#!/bin/bash
# Stamp and tag a release, or verify the metadata committed for a tag.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
verify=false
if [[ ${1:-} == --verify ]]; then
    verify=true
    shift
fi
tag=${1:-}
if [[ $# -ne 1 || ! "$tag" =~ ^([0-9]+)\.([0-9]+)(\.([0-9]+))?(-beta[0-9]*)?$ ]]; then
    echo "Usage: $0 [--verify] MAJOR.MINOR[.PATCH][-beta[N]]" >&2
    exit 1
fi
marketing_version="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[4]:-0}"

podspec=UnrarKit.podspec
framework_plist=Resources/UnrarKit-Info.plist
plists=("$framework_plist" Resources/UnrarKitResources-Info.plist)
# A prepared version may be tagged after additional commits. Its build number
# is one higher than the build immediately before that version was stamped.
current_release=$(plutil -extract AbbeyCodeReleaseVersion raw -o - "$framework_plist" 2>/dev/null) || current_release=
previous=HEAD
if [[ "$current_release" == "$tag" ]]; then
    release_entry="<key>AbbeyCodeReleaseVersion</key>[[:space:]]*<string>${tag//./[.]}</string>"
    stamp=$(git log -1 --format=%H --pickaxe-regex -S"$release_entry" -- "$framework_plist")
    if [[ -z "$stamp" ]]; then
        echo "No committed release metadata for $tag in $framework_plist." >&2
        exit 1
    fi
    previous="$stamp^"
elif "$verify"; then
    echo "$framework_plist declares release '$current_release', expected '$tag'." >&2
    exit 1
fi
previous_build=$(git show "$previous:$framework_plist" | plutil -extract CFBundleVersion raw -o - -)
if ! [[ "$previous_build" =~ ^[0-9]+$ ]]; then
    echo "Expected a numeric build number in $previous:$framework_plist, found '$previous_build'" >&2
    exit 1
fi
build_number=$((10#$previous_build + 1))

version_line='^([[:blank:]]*s\.version[[:blank:]]*=[[:blank:]]*)"([^"]+)"$'
pod_version=$(sed -nE "s/$version_line/\\2/p" "$podspec")
if [[ -z "$pod_version" ]]; then
    echo "Missing release version in $podspec" >&2
    exit 1
fi
if "$verify"; then
    if [[ "$pod_version" != "$tag" ]]; then
        echo "$podspec declares $pod_version, expected $tag" >&2
        exit 1
    fi
    for plist in "${plists[@]}"; do
        version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
        build=$(plutil -extract CFBundleVersion raw -o - "$plist")
        release=$(plutil -extract AbbeyCodeReleaseVersion raw -o - "$plist")
        if [[ "$release" != "$tag" || "$version" != "$marketing_version" || "$build" != "$build_number" ]]; then
            echo "$plist declares $release, $version ($build), expected $tag, $marketing_version ($build_number)" >&2
            exit 1
        fi
    done
    exit 0
fi

if ! git diff --quiet HEAD -- . ':(exclude)Scripts/set-version.sh'; then
    echo "Commit the outstanding changes before preparing a release." >&2
    exit 1
fi
if git show-ref --verify --quiet "refs/tags/$tag"; then
    echo "Tag $tag already exists." >&2
    exit 1
fi
./Scripts/get-release-notes.py "$tag" --beta-notes-check
notes=$(./Scripts/get-release-notes.py "$tag")
if [[ -z "$notes" ]]; then
    echo "Add release notes for $tag to CHANGELOG.md." >&2
    exit 1
fi

for plist in "${plists[@]}"; do
    plutil -replace AbbeyCodeReleaseVersion -string "$tag" "$plist"
    plutil -replace CFBundleShortVersionString -string "$marketing_version" "$plist"
    plutil -replace CFBundleVersion -string "$build_number" "$plist"
done
sed -i '' -E "s/$version_line/\\1\"$tag\"/" "$podspec"

if ! git diff --quiet HEAD -- Scripts/set-version.sh; then
    echo "Version files updated. Commit the modified set-version.sh before tagging." >&2
    exit 2
fi
if ! git diff --quiet HEAD -- "$podspec" "${plists[@]}"; then
    git commit -m "Set release version to $tag (build $build_number)" -- "$podspec" "${plists[@]}"
fi
git tag -a "$tag" -m "$notes"
