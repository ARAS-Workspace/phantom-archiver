#!/usr/bin/env bash
# Trigger the mac-staging workflow: signed and notarized DMGs as workflow artifacts, no GitHub Release.
# The version is read from project.yml (MARKETING_VERSION); 0.0.0 is accepted, so signing and notarization can be
# tried before the first bump. Tags HEAD as staging-v<version> and pushes the tag to the remote of
# ARAS-Workspace/phantom-archiver, once HEAD is the tip of its main and mac-build passed on it; mac-test's state on
# HEAD is shown, not required.
# Usage: .github/scripts/staging.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
# shellcheck source=release-checks.sh
source "${SCRIPT_DIR}/release-checks.sh"

VERSION="$(read_version "${REPO_ROOT}/project.yml")"
TAG="staging-v${VERSION}"
REMOTE="$(find_remote "${REPO_ROOT}")"
HEAD="$(git -C "${REPO_ROOT}" rev-parse HEAD)"

echo "Version : ${VERSION}"
echo "Tag     : ${TAG}"
echo "Remote  : ${REMOTE} (${REPO})"
echo "Commit  : ${HEAD:0:7} $(git -C "${REPO_ROOT}" log -1 --format=%s HEAD)"

require_head_is_main "$HEAD"
require_green mac-build.yml "$HEAD"
echo "mac-test: $(run_state mac-test.yml "$HEAD" || true)"
echo ""

exists=0
remote_tag_exists "$TAG" || exists=$?
if [[ "$exists" -eq 2 ]]; then
    echo "ERROR: could not read the tags of ${REPO}" >&2
    exit 1
fi
if [[ "$exists" -eq 0 ]] || git -C "${REPO_ROOT}" rev-parse -q --verify "refs/tags/${TAG}" > /dev/null; then
    echo "Tag ${TAG} already exists."
    printf "Delete and recreate it on %s? [y/N]: " "${HEAD:0:7}"
    read -r confirm
    if [[ "$confirm" != "y" ]]; then
        echo "Aborted."
        exit 1
    fi
    git -C "${REPO_ROOT}" tag -d "${TAG}" 2> /dev/null || true
    if [[ "$exists" -eq 0 ]]; then
        git -C "${REPO_ROOT}" push "${REMOTE}" ":refs/tags/${TAG}"
    fi
fi

git -C "${REPO_ROOT}" tag "${TAG}" "${HEAD}"
git -C "${REPO_ROOT}" push "${REMOTE}" "refs/tags/${TAG}"

echo ""
echo "Staging triggered: ${TAG}"
echo "Watch: gh run list --repo ${REPO} --workflow mac-staging.yml"
