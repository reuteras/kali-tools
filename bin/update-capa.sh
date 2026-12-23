#!/bin/bash
# Install or update capa by Mandiant, https://github.com/mandiant/capa
# From the description:
# capa detects capabilities in executable files. You run it against
# a PE file or shellcode and it tells you what it thinks the program
# can do. For example, it might suggest that the file is a backdoor,
# is capable of installing services, or relies on HTTP to communicate.
#
# To upgrade: change VERSION and the SHA256 values (the digests shown for
# the release assets on GitHub).

set -euo pipefail

VERSION="10.0.0"
SHA256_AMD64="96cb5115f495024a478b0e9f9f77f9027058155589235fbd4c50e7382055fcca"
SHA256_ARM64="1da5512f75220c79e2f9f59609673af7329828f91b1d020ada60b859221d9793"
BIN_DIR="$HOME/bin"

case "$(uname -m)" in
x86_64)
    asset="capa-v${VERSION}-linux.zip"
    sha256="$SHA256_AMD64"
    ;;
aarch64)
    asset="capa-v${VERSION}-linux-arm64.zip"
    sha256="$SHA256_ARM64"
    ;;
*)
    echo "Unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

if [[ -x "$BIN_DIR/capa" && "$("$BIN_DIR/capa" --version 2>&1)" == *"v${VERSION}"* ]]; then
    exit 0
fi

mkdir -p "$BIN_DIR"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL -o "$TMP_DIR/$asset" \
    "https://github.com/mandiant/capa/releases/download/v${VERSION}/${asset}"
echo "$sha256  $TMP_DIR/$asset" | sha256sum --check --quiet
unzip -q -o "$TMP_DIR/$asset" -d "$TMP_DIR"
install -m 755 "$TMP_DIR/capa" "$BIN_DIR/capa"
echo "Installed capa v${VERSION} in $BIN_DIR."
