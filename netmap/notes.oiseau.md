## Layout

- **Internet → OPNsense** (firewall, `192.168.1.1`, MAC `58:9c:fc:10:fb:d3`) → a chain of three UniFi switches → the **Dell PowerConnect 2816** (`192.168.1.235`) on its **g6**. The **Dell PowerConnect 2808** (`192.168.1.236`, DNS `dell-switch-2-upstairs`) hangs off the 2816's **g9**.
- **The UniFi chain** (from the UniFi API, 2026-11-30):
  - **unifi-flex-etage2** ("niveau 2", living room): p3 OPNsense · p1 vonageca · p2 → unifi-flex-etage3 · p5 **unifi-1** (AP "en bas").
  - **unifi-flex-etage3** ("cuisine niveau 3", kitchen): p4 uplink to etage2 · p3 cv-ai · p2 → il-lv39-l1.
  - **il-lv39-l1** ("USW Flex bureau Lars"): p2 uplink to etage3 · p3 mac-studio · p4 → **the 2816's g6** (1 Gb/s) · p5 zotique3.
- **Dell 2816 ports:** g2 **unifi-2** (`.242`, AP) and its wifi clients · g3 obi (`.251`) · g6 uplink · g8 laser (`.230`, Brother printer) · g9 the 2808.
- **Dell 2808 ports:** g1 uplink to the 2816's g9 · g3 the **Hilo hub** (`hilo`, `.247`) · g4 oiseau · g5 inkjet (`.231`, Epson) · g7 the **Lutron hub** (`Lutron-hub`, `.240`) · g8 hubitat (`.246`).
- Names come only from DHCP reservations on OPNsense (via DNS). Never set them in UniFi.
- **Reverse DNS for VLAN 10:** the PTRs live in Dnsmasq (port 53053 on OPNsense). Unbound answers private reverse zones itself, so it needs a Query Forwarding entry `10.168.192.in-addr.arpa` → `127.0.0.1` port 53053, like the one for `1.168.192.in-addr.arpa`. Added 2026-12-05. Without it the map shows IoT devices as bare addresses.

## UniFi

- Managed by the UniFi OS server on oiseau (<https://oiseau:11443/>). The map reads its API with a **view-only** login (`~/.config/netmap/ubiquity.pass`): switch ports, uplinks, wired and wireless clients. Home Assistant's UniFi integration is the fallback for wireless clients only.
- **Switches:** three USW-Flex-2.5G-5 (model code USWED35): "USW Flex bureau Lars" (`84:78:48:68:6d:79`, DNS `il-lv39-l1`, `.20`), "USW Flex 2.5G 5 niveau 2" (`…:65:11`, `unifi-flex-etage2`, `.239`, living room), "USW Flex cuisine niveau 3" (`…:71:6e`, `unifi-flex-etage3`, `.238`, kitchen).
- **Access points:** two UAP-AC-Lite: "UAP-AC-Lite en bas" (`fc:ec:da:89:0b:7c`, `unifi-1`, `.241`, living room, upstream of the 2816) and "UAP-AC-Lite en haut" (`fc:ec:da:89:0b:00`, `unifi-2`, `.242`, on the 2816's g2).
- **Wifi networks:** `prudhomme-base` (VLAN 1) and `IoT-wifi` (VLAN 10).

## VLANs

- **VLAN 1:** the main LAN, `192.168.1.0/24`, untagged on every port.
- **VLAN 10 "IoT":** `192.168.10.0/24`, gateway `192.168.10.1` on OPNsense. Defined on the UniFi gear; almost all IoT devices are on wifi.
- On the Dells, VLAN 10 exists on the **2816 only**: **tagged on g2** (unifi-2) and **g6** (uplink). Set on 2026-11-29.
  - The 2808 and the 2816's g9 carry VLAN 1 only. A VLAN 10 device or AP moved behind the 2808 needs VLAN 10 on the 2808 (its uplink g1 tagged) and on the 2816's g9 too.
- **IoT reservations** (OPNsense): panneau `.111`, robovac `.112`, smartlife-cabinet `.114`, smartlife-bureau `.115`, smartlife-ac `.116`, wyze1–4 `.121`–`.124`, Nest-Hello `.125`.
  - The smartlife-ac reservation was typed as `198.168.10.116` (2026-11-29). It must read `192.168.10.116`.
- Stays on VLAN 1 on purpose: hubitat (`.246`).

## Dell switches

- **Dell PowerConnect 2816:** MAC `5c:26:0a:c2:dc:02`, DHCP address `192.168.1.235`. Backbone of this map.
- **Dell PowerConnect 2808:** MAC `a4:ba:db:8b:2b:2b` (management; the 2816 sees `…:2b:2c` on g9), DHCP address `192.168.1.236`.
- Both were factory-reset and put in managed mode on 2026-11-29. Same admin password on both, in `~/.config/netmap/dell-2808.pass` on oiseau.
- **After a factory reset** a Dell comes up at `192.168.2.1`, user `admin`, no password. To reach it from oiseau: `sudo ip addr add 192.168.2.2/24 dev enp1s0`, then `ssh -L 8080:192.168.2.1:80 oiseau` and browse `http://127.0.0.1:8080/`. Remove the address afterwards.
- The web UI quirks are the same as on hibou's Dell: don't click Apply on the "Restore Saved Configuration" page (it reboots), and use `127.0.0.1`/a private window against "Request Entity Too Large".
- **Spanning tree:** the Dells run RSTP. With default priorities (32768 everywhere) the 2816 won the root election on its lower MAC (`5c:26…` beats the UniFi `84:78…`), so the whole tree was rooted on the Dell. On 2026-11-30 the 2816's bridge priority was set to **61440**. The root is now unifi-flex-etage2 (`32768-84:78:48:68:65:11`), and the 2816's root port is g6 (cost 16004, via il-lv39-l1). The 2808 (`a4:ba…`) can't win at 32768 against the UniFi switches, but 61440 there too keeps it that way.
- **UniFi priorities aren't in effect:** the UniFi API lists etage2 0, cuisine 4096 and bureau 8192, but their BPDUs carry 32768. etage2 is root only because it has the lowest MAC of the three.
- **Volatile UOS topology:** the UOS server sometimes draws the Dells' management MACs and obi as direct clients of etage2. These MACs rarely send traffic, and the controller attaches them to whichever switch still has them in its MAC table. It isn't a loop: the 2816 sees all UniFi-side MACs only on g6.
- **Not confirmed:** whether VLAN changes survive a reboot without an explicit save. After a restart, check that VLAN Membership on the 2816 still shows VLAN 10 with g2 and g6 marked T.

## Home Assistant on oiseau

- Integrations that depend on addresses: **lutron_caseta** (host `192.168.1.240`), **homekit_controller** (the Smart Bridge 2, found by mDNS), **hubitat** (`192.168.1.246`), **unifi** (the UOS server on oiseau), **hilo** (cloud), **zha** (SMLIGHT SLZB-07).

## Planned: Lutron and Hilo hubs to VLAN 10

- **What each needs on VLAN 10:**
  - **Hilo hub:** internet only. The Hilo app and HA's hilo integration go through the cloud. Nothing on the LAN talks to it.
  - **Lutron Smart Bridge 2:** internet (Lutron app away from home, firmware), plus **LAN → IoT** connections from HA on oiseau (LEAP, TCP 8081 and 8083) and HomeKit, and **mDNS** across the two VLANs (`_lutron._tcp`, `_hap._tcp`, `_leap._tcp`) so HomeKit, the Lutron app at home and HA's homekit_controller can find it.
- **1. Prepare OPNsense (nothing moves yet):**
  - DHCP reservations on the IoT interface: `hilo` → `c0:61:9a:40:26:77` and `lutron-hub` → `68:5e:1c:87:d6:46`, both in `192.168.10.x`. Keep the VLAN 1 reservations until the end.
  - Firewall, IoT → LAN: keep blocked. LAN → IoT: allow at least oiseau (`192.168.1.3`) to the Lutron reservation on TCP 8081, 8083 and the HomeKit port (4548 today; it can change, so allowing oiseau to the whole bridge is simpler). Replies are stateful, so no IoT → LAN rule is needed.
  - **mDNS repeater:** install `os-mdns-repeater` (or `os-udpbroadcastrelay` for 5353) and repeat between LAN and IoT. Without it, HomeKit and homekit_controller lose the bridge.
  - Check that IoT has internet and DNS. The wifi IoT devices working says it does.
- **2. Carry VLAN 10 to the 2808 (no device moves yet).** Both hubs are on the 2808 (Hilo g3, Lutron g7).
  - **2816:** tag VLAN 10 on **g9** as well: egress bitmap `4480` + 248 zeros (g2, g6, g9).
  - **2808:** create VLAN 10 "IoT" and tag it on **g1** (uplink). Nothing untagged yet.
  - Nothing changes for the devices already there, because VLAN 1 stays untagged everywhere.
- **3. Hilo hub (g3) first: low risk, cloud only.**
  - On the 2808, make **g3** an untagged member of VLAN 10 with **PVID 10** (`vlan_iterface.htm`). Check that g3 left VLAN 1: the default VLAN can't be edited in the web UI, so confirm in VLAN Membership that VLAN 1 no longer lists g3.
  - Power-cycle the hub so it asks for a new lease, check it gets its `192.168.10.x` reservation, and check the Hilo app shows the thermostats online.
  - **Alternative with no Dell port change:** plug the hub into a UniFi switch port and set that port's Native VLAN to IoT.
- **4. Lutron bridge (g7).**
  - Same as the Hilo hub: g7 untagged in VLAN 10 with PVID 10, out of VLAN 1.
  - Power-cycle the bridge and check it gets its `192.168.10.x` address. Its Pico remotes and switches keep working throughout (they talk to the bridge by radio).
  - **HA lutron_caseta:** the host is stored in the config entry. Reconfigure it to the new address, or delete and re-add it (re-adding needs the bridge's pairing button).
  - **HomeKit / homekit_controller:** should reconnect by itself once mDNS is repeated. If not, check the repeater first.
  - Check the Lutron app at home (local) and away (cloud).
- **5. Clean up:** delete the old VLAN 1 reservations, update these notes and `inventory.oiseau.json`, and re-run the map. The map reads the 2816's MAC table for VLAN 1 only, so after the move the hubs appear through their IoT addresses, not under g9.
- **Rollback:** put the 2808 port back to VLAN 1 untagged with PVID 1 and power-cycle the hub. It gets its old VLAN 1 reservation back as long as that hasn't been deleted.

## How this map is built

See the **Implementation** tab (`netmap/README.md` in the [home-nginx repository](https://github.com/larsvilhuber/home-nginx)).
