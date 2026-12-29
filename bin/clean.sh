#!/bin/bash
# Remove cached packages and fill free space with zeros so the virtual disk
# can be shrunk.

sudo apt-get -y autoremove
sudo apt-get autoclean
sudo apt-get clean

# Remove the file even if the script is interrupted, otherwise the disk stays full.
trap 'rm -f "$HOME/zero"' EXIT

# dd stops with "No space left on device", which is expected.
dd if=/dev/zero of="$HOME/zero" bs=1M conv=fsync 2> /dev/null || true
sync
