#!/bin/bash
# Install or update usb-inventory on this server from this repo directory. Idempotent.
#   sudo /home/www/usb-inventory/install.sh
# Data (/home/usb-storage) and local config (/etc/usb-inventory/{drives.conf,host}) are never overwritten.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
install -m 755 "$SRC/usb-inventory" /usr/local/sbin/usb-inventory
install -d /usr/local/share/usb-inventory
install -m 644 "$SRC/ui.js" "$SRC/ui.css" /usr/local/share/usb-inventory/
install -m 644 "$SRC/systemd/99-usb-inventory.rules" /etc/udev/rules.d/
install -m 644 "$SRC"/systemd/usb-inventory*.service "$SRC"/systemd/usb-inventory*.timer /etc/systemd/system/
install -d /etc/usb-inventory /home/usb-storage
[ -e /etc/usb-inventory/drives.conf ] || \
  echo "# <filesystem-uuid> <name>   -- add with: usb-inventory enroll /dev/sdX1 [name]" > /etc/usb-inventory/drives.conf
udevadm control --reload
systemctl daemon-reload
systemctl enable --now usb-inventory-all.timer
/usr/local/sbin/usb-inventory reindex
echo "installed; this server is: $(/usr/local/sbin/usb-inventory list | head -1)"
