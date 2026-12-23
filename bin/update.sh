#!/bin/bash
# Update all installed packages without questions.

set -euo pipefail

sudo DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none apt-get \
    -o DPkg::Lock::Timeout=600 update
sudo DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none apt-get \
    -o DPkg::Lock::Timeout=600 \
    -o Dpkg::Options::=--force-confold \
    -o Dpkg::Options::=--force-confdef \
    -y dist-upgrade
