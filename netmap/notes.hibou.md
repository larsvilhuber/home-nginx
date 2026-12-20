## Layout

- **Internet → belier** (pfSense firewall, `192.168.1.1`) → **usw-flex-1** (UniFi USW-Flex-2.5G-5, `192.168.1.245`).
- Flex ports: 1 belier (uplink), 2 hibou, 3 cerf, 4 free (reolink-hub was there until December 2026), 5 the **Dell PowerConnect 2816** (`192.168.1.250`), on the Dell's g16.
- The Dell is the backbone for everything else: g3 eero-sous-sol ("Basement"), g7 eero-salon ("Living room"), g6 the roof switch **usw-lite-8-poe** (`192.168.1.246`), plus wired devices on g1, g10 and g14.
- Names come only from DHCP on pfSense (via DNS). They are never set in eero or UniFi.

## VLANs

- **VLAN 1:** the main LAN, `192.168.1.0/24`, untagged on every port.
- **VLAN 10 "IoT":** the **IoT-wifi** network, `192.168.10.0/24`, gateway `192.168.10.1` on pfSense. The UniFi APs send it tagged.
- On the Dell, VLAN 10 is **tagged on g6** (roof switch, both UniFi APs) and **g16** (uplink to the Flex and pfSense). It was set on 2026-11-28.
- **The UniFi switches need no VLAN setup for this:** their ports are at the default (native VLAN 1, all tagged VLANs allowed), so VLAN 10 passes through. Checked on 2026-12-19 after the roof switch was replaced: IoT-wifi devices on both APs answer. Don't set "Tagged VLAN Management" to block on the roof switch's port 8 (uplink) or ports 1 and 3 (the APs).
- **A wired IoT device** (which doesn't tag) does need a setting: in UniFi, set its switch port's Native VLAN to IoT.
- If an IoT-wifi access point or VLAN 10 device moves to another Dell port, that port needs VLAN 10 tagged too. Otherwise its devices connect to the wifi but can't reach anything.
- History: switching the Dell to managed mode on 2026-11-27 left it with VLAN 1 only. That silently cut off all IoT-wifi devices until VLAN 10 was added.

## Dell PowerConnect 2816

- Managed mode, address from DHCP (reserved at `192.168.1.250` on pfSense). Web UI at <http://192.168.1.250/>, user `admin`.
- **"Restore Saved Configuration" page after every login:** don't click Apply there, because that reloads the saved configuration and reboots the switch. To get past it, run `document.cookie="checked=true;path=/"` in the browser console, then open `/home.htm`.
- **"Request Entity Too Large" errors:** the web server has a tiny header limit. Use a private window, or `127.0.0.1` instead of `localhost` when tunnelling.
- **Telnet (port 23):** this is a factory debug shell, not a management interface, and it can't be turned off from the web UI.
- **SNMP:** v2c read-only is enabled.
- **Cable test:** System → Diagnostics → Integrated Cable Test. Running it drops that port for a few seconds.
- **Not confirmed:** whether changes survive a reboot without an explicit save. After a restart, check that VLAN Membership still shows VLAN 10 with g6 and g16 marked T.

## Roof (Dell g6)

- **UniFi USW-Lite-8-PoE** (`usw-lite-8-poe`, `192.168.1.246`, MAC `74:fa:29:64:10:bd`), since 2026-12-19. 8 gigabit ports; ports 1-4 are PoE+, 52 W in total.
  - Ports: 1 unifi-bateau, 2 reolink-entree (a 100 Mb/s camera), 3 Unifi-Maison, 8 uplink to the Dell's g6. The others are free; only port 4 of those has PoE.
  - It replaced a TRENDnet TPE-S50, whose 10/100 ports held the whole roof to 100 Mb/s. The uplink and both APs now run at 1 Gb/s.
- **UniFi APs:** unifi-bateau (`.240`) and Unifi-Maison (`.241`, DNS name `unifi-outside`), both UAP-AC-Mesh. Rated 867 Mb/s at 5 GHz and 300 Mb/s at 2.4 GHz.
  - unifi-bateau sits at the end of a 100 m PoE run.
  - MACs: unifi-bateau `f4:92:bf:29:24:30`, Unifi-Maison `f4:e2:c6:13:c0:0c`.
  - Both now report the roof switch as their uplink (behind the TRENDnet, each reported the other).
- The Dell in between isn't a UniFi device, so the roof switch reports no uplink switch of its own in UniFi. This map gets that link from the Dell's MAC table.

## eero

- Two nodes: eero-salon (`.242`, "Living room", Dell g7) and eero-sous-sol (`.243`, "Basement", Dell g3), wifi network `belanger-base`.
- **No local API:** clients and which node each one is on come from the eero integration in Home Assistant, logged in with a separate eero admin account.

## Other

- **BirdNET Pi** (`192.168.1.23`): on wifi (Unifi-Maison). Its ethernet port is a private point-to-point link: the Pi is `192.168.2.1` and the wifi microphone `192.168.2.14`. Because of that, `192.168.2.1` can appear to answer on the LAN through the Pi's wifi.
- **hibou** has a second interface: USB wifi `hibou-wifi` (`192.168.1.24`), on eero Basement.

## Planned

- **Move the Reolink devices to IoT (VLAN 10)**, all together so the hub sees every camera on one network:
  - reolink-camera: change its wifi network to IoT-wifi in the Reolink app.
  - reolink-hub: being replaced by a Reolink **Hub 2** (December 2026), MAC `ec:71:db:d3:e3:00`, on Dell g7 behind eero-salon, at `192.168.1.102` from the DHCP pool on 2026-12-19. The `reolink-hub` name and `.253` reservation on pfSense still belong to the old hub (`ec:71:db:1b:2e:17`). It can't use VLAN 10 behind an eero. It needs a cable to a UniFi switch port (Native VLAN IoT) or a Dell port (VLAN 10 untagged, PVID 10).
  - reolink-exterieur (was on Dell g2, which has no link since December 2026): its Dell port needs VLAN 10 untagged with PVID 10, or set the VLAN on a UniFi port if it moves there.
  - reolink-entree (roof switch port 2): set that port's Native VLAN to IoT in UniFi.
  - Then: re-add the cameras in the hub over the LAN (its own wifi is no longer needed for them), add DHCP reservations for `192.168.10.x` on pfSense, and update Home Assistant's Reolink integration and go2rtc with the new addresses.
- **Indoor IoT coverage** (robovac etc. now reach the outside APs): a small indoor UniFi AP on a Dell port with VLAN 10 tagged. Don't reuse the IoT-wifi name on the eeros: they can't tag VLAN 10, and devices would roam between two different networks.

## How this map is built

See the **Implementation** tab (`netmap/README.md` in the [home-nginx repository](https://github.com/larsvilhuber/home-nginx)).
