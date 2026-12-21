## What this is

- `netmap.py` builds a static map of the LAN it runs on: **https://hibou/netmap.html** and **https://oiseau/netmap.html**. Each page has a desktop SVG map plus one tab per managed switch, the network notes and these implementation notes.
- **Sites:** hibou and oiseau are separate networks (both `192.168.1.0/24`). One script serves both. The site is picked by `--site`, else `/home/www/host.txt`, else the first label of the hostname (the same rule as the landing page; never by IP). Its settings (backbone Dell address and MAC, interface, password file, firewall name) are in `SITES` at the top of `netmap.py`.
- **Repository:** [larsvilhuber/home-nginx](https://github.com/larsvilhuber/home-nginx), folder `netmap/`. It's checked out at `/home/www` on each server, which nginx serves (Caddy terminates TLS in front of it).
- **Files in `netmap/`:**
  - `netmap.py` — the generator.
  - `inventory.<site>.json` — hand-kept facts, one per site.
  - `notes.<site>.md` — the network notes tab, one per site.
  - `README.md` — this tab, shared.
- **Generated, not in git:** `/home/www/netmap.html`. The old `/switchmap.html` is a committed redirect to it.

## Running it

- **Cron** (user `vilhuber`, daily, on each server): `15 5 * * * /home/www/netmap/netmap.py >/dev/null 2>> $HOME/.cache/netmap/netmap.err`
- **By hand:** `/home/www/netmap/netmap.py`. Add `--no-sweep` to skip the LAN ping sweep, `--out FILE` to write elsewhere, or `--site NAME` to override the site.
- A run takes about 20 s with the sweep. Errors go to stderr. Optional sources that fail are skipped, and the page still builds.
- **State:** `~/.cache/netmap/dell-2816-counters.json` holds the previous Dell receive counters (bytes, packets and size classes, per port). The traffic column is the difference between two runs.

## Credentials (`~/.config/netmap/`, mode 600, never in git)

- The Dell web UI password for user `admin`, one line: `dell-2816.pass` on hibou; `dell-2808.pass` on oiseau (its 2808 and 2816 share it).
- `ha.token` — a Home Assistant long-lived token for the non-admin HA user `claude`.
  - HA logs every LAN address in automatically (`trusted_networks`), so getting a token needs a password login done as an API flow: `/auth/login_flow` with handler `["homeassistant", null]`, then `/auth/token`, then the websocket message `auth/long_lived_access_token`.
- The UniFi OS login as `login:password`, one line (split at the first colon): `unifi.pass` on hibou (the local account HA's UniFi integration uses, `hauser`); `ubiquity.pass` on oiseau (a view-only account). Set per site as `unifi_pass` in `SITES`.
- On oiseau, `hauser.pass` holds the HA login of user `claude` (`login:password`). It was used once to mint `ha.token` by the login flow described above.

## Data sources and how they are read

- **Dell PowerConnect 2816** (hibou `192.168.1.250`, oiseau `192.168.1.235`): web UI scraping. It has no usable API and no LLDP, and its SNMP isn't used here.
  - **Login:** POST `/config/log_off_page.htm` with `userName$query` and `password$query`; this sets a session cookie.
  - **MAC table:** `/config/address_dynamic.htm?Filter:…`, read from the `dot1qTpFdbAddress$repeat?N` and `dot1qTpFdbPort$repeat?N` inputs.
  - **Port status:** `/config/port_config.htm?[PortConfigTable]Query:ifIndex=N` (fields `ifOperStatus`, `ifSpeed`, `swIfDuplexOperMode`, `ifAlias`).
  - **Counters:** `/config/rmon_stats.htm?[rmonStats]Query:etherStatsIndex=N`; "Received Bytes (Octets)", "Received Packets" and the packets per frame-size class. The byte counter is 32-bit and wraps every 4.3 GB, so the size classes are used to work out how often it wrapped between two runs; a drop in any packet counter means they all restarted.
  - **Logout:** `/config/log_out.htm`. Query strings contain `[ ]`, so with curl use `-g`.
- **Home Assistant** (`http://127.0.0.1:8123/api/states`, Bearer token):
  - **eero integration** (schmittx/home-assistant-eero, a separate eero admin account): device trackers with `network_name`, `connected_to` (the node: "Basement" or "Living room") and `connection_type`.
  - **UniFi Network integration:** client device trackers with `ap_mac`, `essid` and `radio` (ng = 2.4 GHz, na = 5 GHz). They're disabled by default in HA; they were enabled by hand on 2026-11-27. They carry **no switch-port data for wired clients**.
- **hibou itself:**
  - a parallel ping sweep of `192.168.1.0/24` on `eno1`, then `ip neigh` for MAC→IP;
  - its own interface MACs;
  - the default route, to find the router;
  - reverse DNS through pi-hole and pfSense for names (the only name source);
  - the IEEE OUI list for vendors.
- **UniFi Network API** (UOS server on hibou):
  - **Login:** POST `https://127.0.0.1:11443/api/auth/login` with `{username, password}`; this sets a cookie.
  - **Clients:** `/proxy/network/api/s/default/stat/sta`. Wired clients have `sw_mac` and `sw_port`; wireless ones have `ap_mac`, `essid` and `radio`.
  - **Devices:** `/stat/device`, for each UniFi switch's `port_table` (up, speed, PoE) and its `uplink.port_idx`.
  - When the API works it's the source for UniFi wireless clients. If it fails, the script falls back to the HA trackers.

## How devices are placed

- **The Dell is the backbone:** each Dell port's MAC list is split into nested nodes, in this order:
  1. UniFi APs seen on the port, each with its wireless clients (from UniFi, wherever the Dell saw them);
  2. eero nodes whose clients mostly appear on the port, with their clients;
  3. UniFi switches named in the inventory;
  4. everything else.
- **Inventory boxes:** if the site's inventory has a box for the port (for an unmanaged switch; hibou's g6 had one for its TRENDnet until 2026-12-19), the port's nodes go inside it.
- **Uplink:** the Dell port where the router's MAC appears is its uplink. If the UniFi API puts the Dell's MAC on a UniFi switch port, everything on that Dell port is drawn on the UniFi side:
  - The UniFi switches form a tree from each device's `uplink` (`uplink_mac`, `uplink_remote_port`): oiseau has a chain of three between the router and the Dell. The top of the tree sits under the router.
  - Each device the Dell sees on its uplink port goes to the switch and port the API reports: `sw_mac`/`sw_port` for wired clients, the device's own uplink for UniFi APs. Anything without a known port goes on the switch the Dell hangs off. Wired clients the API puts on these switches are added even if the Dell hasn't seen them (its MAC table empties when an upstream switch restarts).
  - Failing the API, the inventory's `uplink`/`port` entries are used.
- **More Dells behind the backbone** (`extra_dells` in `SITES`; oiseau's 2808 on the 2816's g9): each is read the same way (same password), gets its own tab, and is drawn on the backbone port where its MACs (`macs`) are seen, with its own ports' devices nested under it. Its traffic counters are kept in `~/.cache/netmap/dell-<host>-counters.json`.
- **The Dell's own port MACs** (base MAC + port number, e.g. `…:dc:08` for g6, which sends spanning-tree BPDUs) are not drawn as devices. The same goes for a UniFi switch's port MACs (base MAC + port number).
- **UniFi switches behind the Dell** (hibou's roof USW-Lite-8-PoE on g6): a switch the Dell sees on another port stays behind that port. Its wired clients and APs are nested under it at their ports, and it gets its own tab.
- **Tabs:** the Dell, then one per UniFi switch (router side first, then those behind the Dell), then the notes and these implementation notes.
- **IP addresses:** IPs reported by eero or UniFi are ignored when ARP shows another MAC on that address, or when several clients claim it, because HA keeps stale IPs.
- **UniFi devices' own addresses** come from the UniFi API, not ARP, which can still hold the old address after a change.
- **Names:** only from DNS, which pfSense feeds from DHCP (the owner's rule). Never fall back to eero or UniFi names.
- **Not placed:** clients known to eero or UniFi whose node was never seen on the Dell are listed separately.

## Hand-kept files

- `inventory.<site>.json`:
  - `ports.<n>` — a box drawn around Dell port n (`device`, `detail`, `note`);
  - `devices.<mac>` — `model`, `detail`, and `uplink` (MAC of the switch it plugs into), plus optional `port`.
  - `unmanaged` — switches nothing can report: `name`, `detail`, `note`, `devices` (MACs plugged into it) and optional `behind` (MAC of the device it's cabled to, e.g. an eero; without it, the box sits directly on the Dell port). Only listed devices actually seen on that Dell port are put in the box.
  - Names don't go here.
- `notes.<site>.md` — the network notes. A small Markdown subset: `##` headings, `-` bullets with indented `-` sub-bullets, double-asterisk bold, backtick code, and links written as [text](url) or <url>.

## Changing the Dell's VLANs from a script

- **Create a VLAN:** POST `/config/create_new_vlan.htm` with:
  - `dot1qVlanIndex$add`, `dot1qVlanStaticName$add`;
  - egress, forbidden and untagged port lists set to `00`;
  - `dot1qVlanStaticRowStatus$add=4`, plus the `…VT`/`$current`/`$end…` marker fields the form carries.
- **Set membership:** POST `/config/vlan_member.htm` with:
  - `dot1qVlanIndex$queryStatic`, `dot1qVlanStaticName$query`, `dot1qVlanStaticRowStatus$query=1`;
  - `dot1qVlanStaticEgressPorts$query` = a hex port bitmap that must be **exactly 252 hex characters** (ports 1–999, then the 8 LAGs from index 1000). Leave the untagged and forbidden lists empty when there are none. Tagged-only on g6+g16 is `0401` followed by 248 zeros.
  - A wrong length comes back as "Wrong length" on `/config/error_collector.htm`.
- **Post only what the browser posts.** The page's `formSubmit()` disables fields before submitting: `indexNameRadio`, the `$select` fields, `dot1qVlanName`, `Unauthorized` and every `$add` field (plus `VlanMemberStaticVT$endAdd`). Sending them gets "Might be missing parameters (indexNameRadio)" (nothing changes) or "Entry already exists" (the `$add` part fails, the `$query` part still applies). Load the form for the VLAN first: `vlan_member.htm?[VlanMemberStaticVT]Query:dot1qVlanIndex=N[nameVT]Filter:dot1qVlanStaticName!=''[VlanMemberCurrentVT]Query:dot1qVlanTimeMark=0@dot1qVlanIndex=N[AuthenticatedVlanTable]Query:dot1qFdbId=N`. Check the result in the `dot1qVlanCurrentEgressPorts$query` field.
- Port bitmap: port g1 is the top bit of the first byte, so g2+g6 is `44`, g6+g16 is `0401`, g2+g6+g9 is `4480`.
- **Port VLAN settings** (`vlan_iterface.htm`) are only PVID, accepted frame types and ingress filtering. Leave them at PVID 1 / admit all, except on a port that puts an untagged device on another VLAN.
- Done on hibou's 2816 for VLAN 10 on 2026-11-28, and on oiseau's 2816 on 2026-11-29.

## Known gaps

- The eeros' own ethernet ports are opaque. The eero integration can list wired clients and their node, but only those picked under its "wired clients" option (none on hibou), and never a switch in between. Hence `unmanaged` in the inventory.
- The Dell's MAC table only lists VLAN 1 MAC addresses. IoT-VLAN devices are placed through the UniFi data.
