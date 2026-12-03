# usb-inventory: browsable file lists of offline USB drives

Records the list of files (path, size, date; never the files) on enrolled USB drives,
whenever one is plugged into a server and weekly while attached. Served at
`https://<server>/storage/` (`https://hibou/storage/`, `https://oiseau/storage/`), with
the same paths on every server, so a QR label made for one server works on the others
after changing only the host name.

Code lives here (git); data lives in `/home/usb-storage` (not in git).

## Files

| Repo file | Installed to |
|-----------|--------------|
| `usb-inventory` | `/usr/local/sbin/usb-inventory` |
| `usb-inventory-helper` | `/usr/local/sbin/usb-inventory-helper` (root; mount/umount/README only) |
| `systemd/usb-inventory.{sudoers,polkit.rules,tmpfiles}` | `/etc/sudoers.d/usb-inventory`, `/etc/polkit-1/rules.d/50-usb-inventory.rules`, `/etc/tmpfiles.d/usb-inventory.conf` |
| `ui.js`, `ui.css` | `/usr/local/share/usb-inventory/` (copied to `/home/usb-storage/_assets/` by `reindex`) |
| `systemd/99-usb-inventory.rules` | `/etc/udev/rules.d/` (scan on plug-in) |
| `systemd/usb-inventory@.service` | per-drive scan started by udev |
| `systemd/usb-inventory-all.{service,timer}` | weekly scan of attached drives |
| `../nginx/usb-storage-location.conf` | nginx servers only: symlink in `/etc/nginx/snippets/`, `include`d in the port-80 server block (hibou uses Caddy instead, see below) |

## Permissions: everything runs as `homesync`

* `homesync` (system user, created by `install.sh`; override with `USB_USER=...`) owns
  `/home/usb-storage`, `/etc/usb-inventory/drives.conf` and `/run/usb-inventory` (tmpfiles.d).
  It is also meant to be the user of the later server-to-server sync.
* Scans run in `usb-inventory@<fs-uuid>.service` / `usb-inventory-all.service` with `User=homesync`
  and `AmbientCapabilities=CAP_DAC_READ_SEARCH` (list every file, change none). `usb-inventory scan`
  typed in a shell just starts that unit and shows its log.
* `usb-inventory-helper` (root, `systemd/usb-inventory.sudoers`) is the only command `homesync`
  may sudo: mount read-only with `nosuid,nodev,noexec` under `/run/usb-inventory`, unmount there,
  write the README. It accepts only filesystems on USB devices.
* polkit (`systemd/usb-inventory.polkit.rules`) lets `homesync` start/stop/restart the
  `usb-inventory*` units and nothing else; it is in `systemd-journal` to read their logs.
* Commands: `sudo -u homesync usb-inventory list|enroll|scan|scan-all|readme|reindex`.
* `@USER@` in the `systemd/` templates is filled in by `install.sh`.

Install or update: `sudo /home/www/usb-inventory/install.sh` (idempotent; it never touches
the data or `/etc/usb-inventory/{drives.conf,host}`).

## Several servers

Each server writes **only** its own subtree; nothing is ever merged on disk:

```
/home/usb-storage/
  hosts.json                       servers present here (rewritten locally)
  index.html, <drive>/index.html   page shells (rewritten locally; keep /storage/<drive>/ URLs working)
  _assets/                         ui.js, ui.css
  hosts/<server>/drives.json       that server's summary of the drives it has seen
  hosts/<server>/drives.conf       copy of that server's /etc/usb-inventory/drives.conf
  hosts/<server>/<drive>/state.json             drive info, its snapshots, per-scan log
  hosts/<server>/<drive>/snapshots/<id>/files.tsv
```

* Other servers' subtrees are copied in by a separate sync (see below); `usb-inventory` itself
  never contacts another server.
* The browser (`ui.js`) reads every server's files and combines them: snapshots from all servers
  in one timeline, "last checked" with the server that saw the drive last, per-server "seen" times,
  and the scan log (every scan, including those where nothing changed).
* Enrollment is shared: a drive in any server's published `drives.conf` is recorded by every server.
  Retire a drive on the server where it was enrolled (`usb-inventory list` shows which).
* A scan keeps a new snapshot only if the list differs from the newest one known on any server.

### Sync (not yet set up; to be done together with the space1 ↔ space2 sync)

`usb-inventory` deliberately has no sync. The sync should run as `homesync` with a restricted
ssh key (e.g. `rrsync -ro /home/usb-storage/hosts/<server>` as the forced command on the peer;
`homesync` then needs a login shell there, it is created with `nologin`). What it has to do for these listings:

* For each other server `<peer>`: mirror `<peer>:/home/usb-storage/hosts/<peer>/` to
  `/home/usb-storage/hosts/<peer>/` here (`rsync -rt --delete --delay-updates --exclude='.*' --exclude='*.tmp'`).
  Pull only that one subtree; never write `hosts/<this-server>/` or anything outside `hosts/<peer>/`.
  A failed or skipped run only leaves that peer's part out of date.
* Reading on the peer needs nothing special (the files are world-readable). Writing here needs the
  sync user to own `hosts/<peer>/`: run the sync as `homesync`, which already owns all of `/home/usb-storage`.
* Afterwards run `usb-inventory reindex` (as `homesync`, no privileges needed) so new drives get
  pages and `hosts.json` lists the peer.

### hibou (Caddy)

hibou serves the same directory via Caddy (`handle_path /storage/* { root * /home/usb-storage; file_server }`),
so no web change is needed there; only `install.sh`.

### Upgrading from the single-server version

The first `reindex` moves old `/home/usb-storage/<drive>/{state.json,snapshots}` into
`hosts/hibou/<drive>/` (only hibou ran the old version), rebuilding a scan log from the snapshot
history. On a server other than hibou it also writes stand-in `hosts/hibou/drives.{json,conf}`
until the first sync from hibou replaces that subtree. On-drive `README-hibou-storage.txt` is
replaced by `README-storage-inventory.txt` the next time `usb-inventory readme <drive>` runs.
