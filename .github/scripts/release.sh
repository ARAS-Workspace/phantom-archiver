#!/usr/bin/env bash
# Trigger the mac-release workflow: signed and notarized DMGs published as GitHub's latest release.
# The version is read from project.yml (MARKETING_VERSION) and must be past 0.0.0, with its entry in CHANGELOG.
# Tags HEAD as v<version>, the tag the update check reads, and pushes the tag to origin, once HEAD is the tip of main
# on GitHub and both mac-build and mac-test passed on it. An existing tag is never replaced.
# Usage: .github/scripts/release.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
# shellcheck source=release-checks.sh
source "${SCRIPT_DIR}/release-checks.sh"

VERSION="$(read_version "${REPO_ROOT}/project.yml")"
TAG="v${VERSION}"
HEAD="$(git -C "${REPO_ROOT}" rev-parse HEAD)"

echo "Version : ${VERSION}"
echo "Tag     : ${TAG}"
echo "Commit  : ${HEAD:0:7} $(git -C "${REPO_ROOT}" log -1 --format=%s HEAD)"

if [[ "$VERSION" == "0.0.0" ]]; then
    echo "ERROR: MARKETING_VERSION is 0.0.0; run .github/scripts/bump.sh first" >&2
    exit 1
fi
if ! grep -q -E "^v${VERSION//./\\.} - [0-9]{4}-[0-9]{2}-[0-9]{2}$" "${REPO_ROOT}/CHANGELOG"; then
    echo "ERROR: CHANGELOG has no 'v${VERSION} - <YYYY-MM-DD>' entry" >&2
    exit 1
fi

require_head_is_main "$HEAD"
require_green mac-build.yml "$HEAD"
require_green mac-test.yml "$HEAD"

exists=0
remote_tag_exists "$TAG" || exists=$?
if [[ "$exists" -eq 2 ]]; then
    echo "ERROR: could not read the tags of ${REPO}" >&2
    exit 1
fi
if [[ "$exists" -eq 0 ]] || git -C "${REPO_ROOT}" rev-parse -q --verify "refs/tags/${TAG}" > /dev/null; then
    echo "ERROR: tag ${TAG} already exists; a release tag is never replaced" >&2
    exit 1
fi

echo ""
printf "Release %s from %s? [y/N]: " "${TAG}" "${HEAD:0:7}"
read -r confirm
if [[ "$confirm" != "y" ]]; then
    echo "Aborted."
    exit 1
fi

git -C "${REPO_ROOT}" tag "${TAG}" "${HEAD}"
git -C "${REPO_ROOT}" push origin "refs/tags/${TAG}"

echo ""
echo "Release triggered: ${TAG}"
echo "Watch: gh run list --repo ${REPO} --workflow mac-release.yml"
