#!/bin/sh
# Installs the ai-cloud-claude-tracker browser extension (prebuilt, unpacked)
# into a target directory — no git, no Node/pnpm needed at install time,
# only wget/tar (both present in Alpine's busybox, the base
# ai-cloud-operator's install-tracker-extension init container already
# uses). Meant to be piped straight into sh, the same pattern
# gojnimer-labs/ai-cloud-tracker's own scripts/install.sh already uses:
#
#   wget -qO- https://raw.githubusercontent.com/gojnimer-labs/ai-cloud-claude-tracker/main/scripts/install.sh | sh
#
# TRACKER_INSTALL_DIR (default /extensions/poc) and TRACKER_BRANCH (default
# main) are the only two things a caller should ever need to override —
# TRACKER_INSTALL_DIR must match ai-cloud-operator's own
# trackerExtensionInstallDir constant, passed explicitly by that init
# container rather than relying on this default silently matching.
set -e

REPO="gojnimer-labs/ai-cloud-claude-tracker"
BRANCH="${TRACKER_BRANCH:-main}"
TARGET_DIR="${TRACKER_INSTALL_DIR:-/extensions/poc}"
TARBALL_URL="https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz"

echo "ai-cloud-claude-tracker: installing ${BRANCH} into ${TARGET_DIR}"
mkdir -p "$TARGET_DIR"

TMP_TARBALL="$(mktemp)"
wget -q -O "$TMP_TARBALL" "$TARBALL_URL"

# The tarball's own top-level entry is "ai-cloud-claude-tracker-<branch>/",
# so the prebuilt extension lives at
# "ai-cloud-claude-tracker-<branch>/extension/..." —
# --strip-components=2 drops that prefix so extension/manifest.json lands
# directly at $TARGET_DIR/manifest.json.
tar xzf "$TMP_TARBALL" --strip-components=2 -C "$TARGET_DIR" "ai-cloud-claude-tracker-${BRANCH}/extension"
rm -f "$TMP_TARBALL"

echo "ai-cloud-claude-tracker: installed to ${TARGET_DIR}"
