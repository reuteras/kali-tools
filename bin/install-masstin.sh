#!/bin/bash
# Install masstin, https://github.com/jupyterj0nes/masstin
# masstin parses Windows, Linux and macOS evidence (EVTX, journald, unified
# logs, disk images, triage zips) into a lateral movement timeline and graph.
#
# Upstream publishes no checksums, the hash below is the digest shown for the
# release file on GitHub. The version on crates.io can be older than the GitHub
# release.
#
# To upgrade: change VERSION, SHA256_LINUX (sha256sum of the new binary) and
# COMMIT (the commit of the release tag, built on arm64 as tags can be moved).

set -euo pipefail

VERSION="1.5.3"
SHA256_LINUX="d7c570cf0e1dde3d9c1dceaadefbde628a96d6f9eca84f76978ffc7a1d2cf7ee"
COMMIT="92ee527fe7416a7582622969c93b7c8a7b07bf2d"
BIN_DIR="$HOME/bin"

mkdir -p "$BIN_DIR"

case "$(uname -m)" in
x86_64)
    TMP_DIR=$(mktemp -d)
    trap 'rm -rf "$TMP_DIR"' EXIT
    curl -fsSL -o "$TMP_DIR/masstin" \
        "https://github.com/jupyterj0nes/masstin/releases/download/v${VERSION}/masstin-v${VERSION}-linux"
    echo "$SHA256_LINUX  $TMP_DIR/masstin" | sha256sum --check --quiet
    install -m 755 "$TMP_DIR/masstin" "$BIN_DIR/masstin"
    ;;
aarch64)
    # No prebuilt arm64 binary upstream, build the release commit with Cargo.
    sudo apt-get update
    sudo apt-get install -y build-essential cargo pkg-config
    cargo install --locked --root "$HOME/.local" \
        --git https://github.com/jupyterj0nes/masstin --rev "$COMMIT"
    ln -sf "$HOME/.local/bin/masstin" "$BIN_DIR/masstin"
    ;;
*)
    echo "Unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

echo "Installed masstin v${VERSION} in $BIN_DIR."
