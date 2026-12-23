#!/bin/bash
# Install bbot, https://github.com/blacklanternsecurity/bbot
#
# To upgrade: change VERSION (check the release notes first).

set -euo pipefail

VERSION="3.1.0"

command -v pipx > /dev/null 2>&1 || sudo apt-get install -y pipx

pipx install --force "bbot==${VERSION}"
pipx ensurepath
