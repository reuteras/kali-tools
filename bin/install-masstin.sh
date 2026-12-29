#!/bin/bash
# Install masstin, https://github.com/jupyterj0nes/masstin
# masstin parses Windows, Linux and macOS evidence (EVTX, journald, unified
# logs, disk images, triage zips) into a lateral movement timeline and graph.
#
# Upstream publishes no checksums, the hash below is the digest shown for the
# release file on GitHub. The version on crates.io can be older than the GitHub
# release.
#
# To upgrade: change VERSION and SHA256_LINUX (sha256sum of the new binary).

set -euo pipefail

VERSION="1.5.3"
SHA256_LINUX="520b01304f159bb1a8ed66d857f057a122f10c2af76105b3dd864e9051b63580"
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
    # No prebuilt arm64 binary upstream, build the tagged release with Cargo.
    sudo apt-get update
    sudo apt-get install -y build-essential cargo pkg-config
    cargo install --locked --root "$HOME/.local" \
        --git https://github.com/jupyterj0nes/masstin --tag "v${VERSION}"
    ln -sf "$HOME/.local/bin/masstin" "$BIN_DIR/masstin"
    ;;
*)
    echo "Unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

echo "Installed masstin v${VERSION} in $BIN_DIR."
