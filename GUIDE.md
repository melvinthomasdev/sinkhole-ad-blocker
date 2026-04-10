# 🛡️ Pi-hole DNS Sinkhole — Complete Setup Guide

A local DNS server that blocks ads, trackers, and malicious domains across your **entire home network**. Every device — phones, tablets, smart TVs, IoT gadgets — gets protection without installing anything on each device.

---

## How It Works

```
┌──────────────┐       ┌──────────────┐       ┌──────────────┐
│   Device     │──DNS──▶│   Pi-hole    │──DNS──▶│  Upstream    │
│  (any on     │       │  (this box)  │       │  (Cloudflare │
│   network)   │◀──────│              │◀──────│   / Google)  │
└──────────────┘       └──────────────┘       └──────────────┘
                        │ ✖ ads.google.com
                        │ ✖ tracking.facebook.com
                        │ ✖ malware-c2.evil.com
                        │ ✔ github.com → resolved normally
```

1. Your router tells every device to use Pi-hole as its DNS server
2. Pi-hole checks every DNS request against its blocklists
3. Blocked domains get a **null response** (sinkholed) — ads never load
4. Legitimate domains are forwarded to upstream resolvers (Cloudflare / Google)

---

## Prerequisites

| Requirement | Minimum | Notes |
|---|---|---|
| **Docker** | v20+ | [Install Docker](https://docs.docker.com/get-docker/) |
| **Docker Compose** | v2+ | Included with Docker Desktop |
| **RAM** | 512 MB | Pi-hole is very lightweight |
| **Disk** | 1 GB | For blocklist gravity database |
| **Static IP** | Required | Your host machine needs a fixed IP on your LAN |

---

## Quick Start

### 1. Clone and configure

```bash
cd ad-blocker-local

# Copy the example env and edit your password + timezone
cp .env.example .env
nano .env   # or use any text editor
```

> [!IMPORTANT]
> **Change the default password** in `docker-compose.yml` → `FTLCONF_webserver_api_password` before running setup. The default `changeme` is insecure.

### 2. Run setup

```bash
./setup.sh
```

This will:
- ✅ Check that Docker and Docker Compose are installed
- ✅ Verify port 53 is available
- ✅ Create persistent data directories
- ✅ Pull the latest Pi-hole image
- ✅ Start the container
- ✅ Wait for the health check to pass

### 3. Add blocklists

```bash
./add-blocklists.sh
```

This adds three curated, community-recommended blocklists:

| List | Domains | Purpose |
|---|---|---|
| **HaGeZi Multi Pro** | ~300K | Ads, trackers, analytics — balanced with few false positives |
| **OISD Big** | ~200K | "Zero breakage" comprehensive list |
| **HaGeZi TIF** | ~100K | Threat intelligence — phishing, scams, malware C2 |

### 4. Verify

```bash
./test-pihole.sh
```

### 5. Open the dashboard

Navigate to **http://\<your-ip\>:8080/admin** and log in with your password.

---

## Network-Wide Configuration

To protect your **entire network**, you need to tell your router to use Pi-hole as the DNS server. There are two methods:

### Method A: Change Router DNS (Recommended)

This is the simplest approach and works with most routers.

1. **Assign a static IP** to the machine running Pi-hole
   - Go to your router admin panel (usually `192.168.1.1` or `192.168.0.1`)
   - Find **DHCP Reservation** or **Address Reservation**
   - Bind your Pi-hole machine's MAC address to a fixed IP (e.g. `192.168.1.100`)

2. **Set the DNS server** to Pi-hole's IP
   - In your router's **LAN / DHCP settings**, find the DNS server field
   - Set the **primary DNS** to your Pi-hole IP
   - **Remove** any secondary DNS servers (or devices may bypass Pi-hole)

3. **Renew DHCP leases** on your devices
   - Toggle Wi-Fi off/on, or reboot devices
   - They'll pick up the new DNS settings automatically

> [!WARNING]
> **Set Pi-hole as the ONLY DNS server.** If you add a secondary DNS like `8.8.8.8`, devices will sometimes bypass Pi-hole and ads will leak through.

### Method B: Pi-hole as DHCP Server

Use this if your router doesn't allow changing DNS settings.

1. **Disable DHCP** on your router (only the DHCP server, keep the router itself on)
2. **Enable DHCP** in Pi-hole:
   - Admin → Settings → DHCP → Enable DHCP server
   - Set the IP range (e.g. `192.168.1.50` – `192.168.1.250`)
   - Set the gateway to your router's IP
3. **Reboot** your devices so they request new leases from Pi-hole

> [!TIP]
> Using Pi-hole as the DHCP server gives you **device name visibility** in the query log, making it much easier to see which device is making which requests.

---

## File Structure

```
ad-blocker-local/
├── docker-compose.yml    # Pi-hole container configuration
├── setup.sh              # Automated setup (run first)
├── add-blocklists.sh     # Add curated blocklists (run second)
├── test-pihole.sh        # Verify everything works
├── .env.example          # Example environment variables
├── .gitignore            # Ignore persistent data & secrets
├── GUIDE.md              # This file
├── etc-pihole/           # (created) Pi-hole config & gravity DB
└── etc-dnsmasq.d/        # (created) Custom DNS/DHCP overrides
```

---

## Common Operations

### View logs

```bash
docker logs pihole --tail 100 -f
```

### Update Pi-hole

```bash
docker compose pull
docker compose up -d
```

### Update blocklists (gravity)

```bash
docker exec pihole pihole -g
```

### Check status

```bash
docker exec pihole pihole status
```

### Restart Pi-hole

```bash
docker compose restart
```

### Stop Pi-hole

```bash
docker compose down
```

### Allowlist a domain

If a site breaks, allowlist its domain:

```bash
docker exec pihole pihole -w example.com
```

Or use the admin dashboard: **Domains → Allowlist → Add domain**

---

## Troubleshooting

### Port 53 is already in use

**macOS**: The built-in `mDNSResponder` sometimes binds port 53.

```bash
# Check what's using port 53
sudo lsof -i :53

# If it's mDNSResponder, you can temporarily stop it:
sudo launchctl unload -w /System/Library/LaunchDaemons/com.apple.mDNSResponder.plist

# Re-enable after Pi-hole is running on an alternate port if needed:
sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.mDNSResponder.plist
```

**Linux (Ubuntu/Debian)**: `systemd-resolved` typically occupies port 53.

```bash
# Disable the stub listener
sudo sed -i 's/#DNSStubListener=yes/DNSStubListener=no/' /etc/systemd/resolved.conf
sudo systemctl restart systemd-resolved
```

### Ads still showing

1. **Clear browser cache** — previously loaded ad scripts may be cached
2. **Disable browser DoH** — Chrome/Firefox DNS-over-HTTPS bypasses Pi-hole
   - Chrome: `chrome://settings/security` → Disable "Use secure DNS"
   - Firefox: `about:preferences#privacy` → Disable "DNS over HTTPS"
3. **Check device DNS** — verify the device is actually using Pi-hole:
   ```bash
   nslookup ads.google.com <pihole-ip>
   ```
4. **Add more blocklists** — some ad domains may not be in your current lists

### Smart TV / streaming issues

Some apps (Netflix, YouTube, etc.) may break with aggressive blocking. Solutions:

1. Use Pi-hole **Group Management** to apply lighter filtering to your TV
2. Allowlist specific domains for the problematic service
3. Check the query log to find which domains are being blocked

---

## Upstream DNS Options

The default config uses Cloudflare (`1.1.1.1`) and Google (`8.8.8.8`). You can change this in `docker-compose.yml`:

| Provider | DNS Servers | Privacy |
|---|---|---|
| **Cloudflare** | `1.1.1.1;1.0.0.1` | Good — [privacy policy](https://developers.cloudflare.com/1.1.1.1/privacy/public-dns-resolver/) |
| **Google** | `8.8.8.8;8.8.4.4` | Moderate — query data retained |
| **Quad9** | `9.9.9.9;149.112.112.112` | Good — malware filtering built-in |
| **OpenDNS** | `208.67.222.222;208.67.220.220` | Moderate |

> [!TIP]
> For maximum privacy, consider running [Unbound](https://docs.pi-hole.net/guides/dns/unbound/) alongside Pi-hole as a recursive resolver — this eliminates the need for any third-party upstream DNS.

---

## Security Hardening

- **Change the default password** — never leave `changeme` in production
- **Restrict dashboard access** — use firewall rules to limit port 8080 to your LAN
- **Keep Pi-hole updated** — run `docker compose pull && docker compose up -d` regularly
- **Monitor query logs** — watch for unusual patterns that might indicate compromised devices
- **Enable HTTPS** — configure a reverse proxy (Nginx/Caddy) with a local certificate for the admin panel

---

## Further Reading

- [Pi-hole Official Documentation](https://docs.pi-hole.net/)
- [HaGeZi DNS Blocklists](https://github.com/hagezi/dns-blocklists)
- [OISD Blocklist](https://oisd.nl/)
- [Pi-hole + Unbound Guide](https://docs.pi-hole.net/guides/dns/unbound/)
- [Pi-hole Community Forum](https://discourse.pi-hole.net/)
