#!/bin/bash
# Install bbot, https://github.com/blacklanternsecurity/bbot
#
# To upgrade: change VERSION (check the release notes first).

set -euo pipefail

VERSION="3.1.1"

if ! command -v pipx > /dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y pipx
fi

pipx install --force "bbot==${VERSION}"
pipx ensurepath
