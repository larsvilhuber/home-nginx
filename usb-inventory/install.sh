#!/bin/bash
# Install or update usb-inventory on this server from this repo directory. Idempotent.
#   sudo /home/www/usb-inventory/install.sh             (user: homesync)
#   sudo USB_USER=other /home/www/usb-inventory/install.sh
# Everything runs as the unprivileged USB_USER; root is only used here and by usb-inventory-helper.
# Data (/home/usb-storage) and /etc/usb-inventory/{drives.conf,host} are never overwritten
# (only chowned to USB_USER).
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
U=${USB_USER:-homesync}
render() { sed "s/@USER@/$U/g" "$1"; }

# the user: system account, no password, no login shell (the later sync may need a shell for ssh)
if ! id "$U" >/dev/null 2>&1; then
  useradd --system --user-group --create-home --home-dir "/home/$U" --shell /usr/sbin/nologin \
          --comment "usb-inventory and server sync" "$U"
fi
usermod -aG systemd-journal "$U"            # read the logs of its own units

install -m 755 "$SRC/usb-inventory" /usr/local/sbin/usb-inventory
install -o root -g root -m 755 "$SRC/usb-inventory-helper" /usr/local/sbin/usb-inventory-helper
install -d /usr/local/share/usb-inventory
install -m 644 "$SRC/ui.js" "$SRC/ui.css" /usr/local/share/usb-inventory/

T=$(mktemp); trap 'rm -f "$T"' EXIT
render "$SRC/systemd/usb-inventory.sudoers" > "$T"
visudo -cq -f "$T"
install -m 440 "$T" /etc/sudoers.d/usb-inventory
render "$SRC/systemd/usb-inventory.polkit.rules" > "$T"; install -m 644 "$T" /etc/polkit-1/rules.d/50-usb-inventory.rules
render "$SRC/systemd/usb-inventory.tmpfiles" > "$T";     install -m 644 "$T" /etc/tmpfiles.d/usb-inventory.conf
for f in usb-inventory@.service usb-inventory-all.service; do
  render "$SRC/systemd/$f" > "$T"; install -m 644 "$T" "/etc/systemd/system/$f"
done
install -m 644 "$SRC/systemd/usb-inventory-all.timer" /etc/systemd/system/
install -m 644 "$SRC/systemd/99-usb-inventory.rules" /etc/udev/rules.d/

install -d /etc/usb-inventory /home/usb-storage
echo "$U" > /etc/usb-inventory/user
[ -e /etc/usb-inventory/drives.conf ] || \
  echo "# <filesystem-uuid> <name>   -- add with: sudo -u $U usb-inventory enroll /dev/sdX1 [name]" > /etc/usb-inventory/drives.conf
chown "$U:$U" /etc/usb-inventory/drives.conf
chown -R "$U:$U" /home/usb-storage
rm -f /run/lock/usb-inventory.lock          # from the root-run version

systemd-tmpfiles --create /etc/tmpfiles.d/usb-inventory.conf
udevadm control --reload
systemctl daemon-reload
systemctl enable --now usb-inventory-all.timer
runuser -u "$U" -- /usr/local/sbin/usb-inventory reindex
echo "installed; runs as $U; $(runuser -u "$U" -- /usr/local/sbin/usb-inventory list | head -1)"
