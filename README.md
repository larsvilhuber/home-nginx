# Minimal config for Nginx on home server

## Implementation

- `index.html` is one landing page shared by **hibou**, **oiseau** and **cv-ai**, with a
  tab per machine. JavaScript opens the tab of the machine serving the page, picked by,
  in order:
  1. the first label of the hostname (`hibou`, `hibou.local`, `hibou.<tailnet>.ts.net`, ...);
  2. `/host.txt` on the serving machine (gitignored, one word: `hibou`, `oiseau` or `cv-ai`),
     used when the page is reached by IP or an alias. IPs are never used to guess: both
     sites use 192.168.1.0/24, and Tailscale adds 100.x addresses;
  3. a `#hibou` / `#oiseau` / `#cv-ai` hash in the URL, otherwise Hibou.

  The serving machine's tab gets a green dot; the others can still be browsed. All links
  in `index.html` must be absolute (`https://hibou/...`, not `/...`), because any tab can
  be shown from any machine. Icons under `/icons/` are fine since every machine has them.
- **cerf** (chalet) keeps its own `index.cerf.html`; copy it to `index.html` there
  (and don't commit that copy).
- Setting up a machine:

  ```bash
  cd /home/www
  echo hibou > host.txt   # or oiseau / cv-ai
  ```

  Machines that still have the old, untracked `index.html` copy must remove it before
  the first `git pull` that brings the tracked one (git refuses to overwrite it):
  `rm index.html && git pull`.
- (Optional) Move this to `/home/www/`  and modify `/etc/nginx/sites-enabled/default` to read

```
	# include snippets/snakeoil.conf;

	root /home/www;

```

## USB drive listings

`https://<server>/storage/`: file lists of offline USB drives, unified across hibou and oiseau.
Code, install and sync instructions: [`usb-inventory/README.md`](usb-inventory/README.md).
Data lives in `/home/usb-storage` (not in git).

## Caddy HTTPS proxy

Caddy runs alongside nginx to provide HTTPS. nginx serves on port 80; Caddy terminates
TLS on port 443 (and custom ports) and proxies to the appropriate backend.

Configuration: `/etc/caddy/Caddyfile`

Current port mapping:

| Service        | HTTPS URL              | HTTP backend       |
|----------------|------------------------|--------------------|
| Landing page   | `https://oiseau`       | `localhost:80`     |
| PDF Editing    | `https://oiseau:8445`  | `localhost:8081`   |
| Image Editing  | `https://oiseau:5445`  | `localhost:5173`   |

Caddy uses its **internal CA** (`tls internal`) — browsers will show an untrusted-cert
warning until the CA cert is installed on each client. The cert is served directly
from the landing page at `http://oiseau/caddy-root-ca.crt`.

If Caddy is ever reinstalled or its data directory wiped, a new CA is generated and
the file must be re-copied and re-installed on all clients:

```bash
sudo cp /var/lib/caddy/.local/share/caddy/pki/authorities/local/root.crt /home/www/caddy-root-ca.crt
sudo chmod 644 /home/www/caddy-root-ca.crt
```

### Adding a new HTTPS-proxied service

1. Pick a free port: `ss -tlnp`
2. Add a site block to `/etc/caddy/Caddyfile`:

```
# My new service (proxies http://oiseau:BACKEND_PORT)
oiseau:NEW_PORT {
	tls internal
	reverse_proxy localhost:BACKEND_PORT
}
```

3. Validate and reload:

```bash
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

4. Add a link to `https://oiseau:NEW_PORT/` in the right tab of `index.html` (absolute URL).
5. Update the port mapping table in this README.
