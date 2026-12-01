#!/bin/bash
set -euo pipefail

sha256_digest() {
    shasum -a 256 "$@" | awk '{print "sha256:" $1}'
}

tag=${CIRCLE_TAG:-}
if [[ -z "$tag" ]]; then
    echo "Skipping publication on a branch build"
    exit 0
fi
if ! [[ "$tag" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?(-beta[0-9]*)?$ ]]; then
    echo "Invalid release tag: $tag" >&2
    exit 1
fi
tag_commit=$(git rev-parse --verify "refs/tags/$tag^{commit}")
if [[ "$tag_commit" != "$(git rev-parse HEAD)" ]]; then
    echo "Tag $tag does not point to this checkout" >&2
    exit 1
fi

case "${1:-}" in
    github)
        repo="github.com/${CIRCLE_PROJECT_USERNAME:?}/${CIRCLE_PROJECT_REPONAME:?}"
        archive=release/UnrarKit.xcframework.zip
        asset_name=${archive##*/}
        unzip -tq "$archive"
        notes=$(mktemp)
        trap 'rm -f "$notes"' EXIT
        ./Scripts/get-release-notes.py "$tag" > "$notes"
        release_args=(--repo "$repo" --title "v$tag" --notes-file "$notes")
        if [[ "$tag" == *-beta* ]]; then
            release_args+=(--prerelease)
        fi

        if existing=$(gh release view "$tag" --repo "$repo" --json isDraft,assets); then
            # Only replace an asset when GitHub reports an incomplete upload.
            asset_state=$(jq -r --arg name "$asset_name" '.assets[] | select(.name == $name) | .state' <<< "$existing")
            case "$asset_state" in
                uploaded) ;;
                "") gh release upload "$tag" "$archive" --repo "$repo" ;;
                starter) gh release upload "$tag" "$archive" --repo "$repo" --clobber ;;
                *) echo "Unexpected release asset state: $asset_state" >&2; exit 1 ;;
            esac
            if jq -e '.isDraft' <<< "$existing" >/dev/null; then
                remote_digest=$(gh release view "$tag" --repo "$repo" --json assets |
                    jq -er --arg name "$asset_name" '.assets[] | select(.name == $name and .state == "uploaded") | .digest // ""')
                if [[ -z "$remote_digest" ]]; then
                    remote_digest=$(gh release download "$tag" --repo "$repo" --pattern "$asset_name" --output - | sha256_digest)
                fi
                local_digest=$(sha256_digest "$archive")
                if [[ "$remote_digest" != "$local_digest" ]]; then
                    echo "Draft $tag contains a different $asset_name (GitHub $remote_digest, local $local_digest)." >&2
                    exit 1
                fi
                gh release edit "$tag" "${release_args[@]}" --draft=false
            fi
        else
            gh release create "$tag" "$archive" "${release_args[@]}" --verify-tag
        fi
        ;;
    cocoapods)
        # Trunk versions are immutable. A rerun after a successful push is complete.
        status=$(curl -sS -o /dev/null -w '%{http_code}' "https://trunk.cocoapods.org/api/v1/pods/UnrarKit/versions/$tag")
        case "$status" in
            200) echo "UnrarKit $tag is already on CocoaPods Trunk"; exit 0 ;;
            404) ;;
            *) echo "CocoaPods Trunk returned HTTP $status" >&2; exit 1 ;;
        esac
        ./Scripts/set-version.sh --verify "$tag"
        : "${COCOAPODS_TRUNK_TOKEN:?Set COCOAPODS_TRUNK_TOKEN in the release context}"
        pod spec lint UnrarKit.podspec --fail-fast --skip-tests --allow-warnings
        pod trunk push UnrarKit.podspec --skip-tests --allow-warnings
        ;;
    *)
        echo "Usage: $0 {github|cocoapods}" >&2
        exit 1
        ;;
esac
