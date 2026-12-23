#!/bin/bash
# Install the driver for the Alfa (Realtek RTL88xxAU) card and put it in
# monitor mode. Usage: configure-alfa-monitor.sh [interface], default wlan0.

set -euo pipefail

IFACE="${1:-wlan0}"

# Run update in case clean was run before
sudo apt-get update

sudo apt-get install -y realtek-rtl88xxau-dkms
sudo modprobe 88XXau

sudo ip link set "$IFACE" down
sleep 1
sudo iw dev "$IFACE" set type monitor
sudo ip link set "$IFACE" up
