# prowlarr_installer.sh

One-click **Prowlarr** installer / uninstaller for Ubuntu Server (LTS) and other Debian-based distributions using systemd.

Installs Prowlarr as a native systemd service (no Docker), runs it under a dedicated unprivileged user, and keeps the install path in line with the [official Servarr wiki](https://wiki.servarr.com/prowlarr/installation/linux).

---

## ⚠️ Disclaimer

**Use this script entirely at your own risk.**

- This script is provided **as-is**, with **no warranty** of any kind, express or implied.
- It runs commands as **root** (`sudo`), installs system packages, creates users, writes systemd units, and modifies firewall rules. Review the script before running it on any machine you care about.
- The author is **not responsible** for any damage, data loss, downtime, security issues, or other problems caused by running this script, whether during install, uninstall, or afterwards.
- **No support is provided.** No tickets, no guaranteed bug fixes, no response-time promises. Issues and pull requests may or may not be read.
- Always **back up your data** before running installers/uninstallers on a production server.
- You are responsible for complying with the laws of your country regarding the use of Prowlarr and any indexers you add to it.

If you're not comfortable with any of the above, stop here and install Prowlarr manually using the [official documentation](https://wiki.servarr.com/prowlarr/installation/linux) instead.

---

## Features

- Single script with install, uninstall, and status modes
- Auto-detects CPU architecture (`amd64`, `arm64`, `armhf`) and downloads the matching latest Prowlarr build
- Installs a proper `systemd` unit and enables auto-start on boot
- Opens port `9696/tcp` in UFW only if UFW is active
- Every run writes a timestamped log next to the script
- Uninstall is reversible-friendly — asks before wiping your config/DB, never removes shared apt packages
- `--status` / no-arg mode reports whether Prowlarr is installed, running, and reachable

---

## Requirements

- Ubuntu 22.04 LTS / 24.04 LTS (or any Debian-based distro with systemd)
- `root` / `sudo` access (for install and uninstall only — status works without it)
- Internet access from the server
- Architecture: `amd64`, `arm64`, or `armhf`

The script installs these apt packages if missing:

```
curl  sqlite3  ca-certificates  tar
```

These are **not** removed on uninstall (they're commonly used by other services).

---

## Quick start

```bash
# Make it executable
chmod +x prowlarr_installer.sh

# Install
sudo ./prowlarr_installer.sh -i

# Check status
./prowlarr_installer.sh -s

# Uninstall
sudo ./prowlarr_installer.sh -u
```

When the install finishes, open `http://<your-server-ip>:9696` in a browser.

---

## Usage

```
sudo bash prowlarr_installer.sh [OPTION]
```

| Flag | Long flag | Description | Needs root |
|------|-----------|-------------|------------|
| `-i` | `--install` | Install Prowlarr and enable the systemd service | Yes |
| `-u` | `--uninstall` | Stop, disable, and remove Prowlarr (keeps apt dependencies) | Yes |
| `-s` | `--status` | Show current install status | No |
| `-h` | `--help` | Show help text | No |
| *(none)* | | Show status, then help | No |

---

## What gets installed

| Path | Purpose |
|------|---------|
| `/opt/Prowlarr/` | Application binary and assets |
| `/var/lib/prowlarr/` | Config, indexer definitions, SQLite DB, logs |
| `/etc/systemd/system/prowlarr.service` | systemd unit |
| user/group `prowlarr` | System user the service runs as |

The systemd unit it writes:

```ini
[Unit]
Description=Prowlarr Daemon
After=syslog.target network.target

[Service]
User=prowlarr
Group=prowlarr
Type=simple
ExecStart=/opt/Prowlarr/Prowlarr -nobrowser -data=/var/lib/prowlarr/
TimeoutStopSec=20
KillMode=process
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

---

## Logging

Every install and uninstall run writes a timestamped log to the same folder as the script:

```
prowlarr-install-20260417-143210.log
prowlarr-uninstall-20260417-143810.log
```

The log captures everything you see on the terminal (both stdout and stderr).

Runtime Prowlarr logs are separate:

```bash
journalctl -u prowlarr -f            # live tail
journalctl -u prowlarr -e            # jump to end
ls /var/lib/prowlarr/logs/           # Prowlarr's own log files
```

---

## Uninstall behaviour

The uninstaller is deliberately conservative:

1. Detects whether Prowlarr is installed. Exits cleanly if nothing is found.
2. Shows you exactly what will be removed and asks for confirmation.
3. Asks **separately** whether to delete `/var/lib/prowlarr` (your config/DB). Default is **keep**, so a later reinstall picks up where you left off.
4. Stops + disables the service, removes the unit file, reloads systemd.
5. Removes `/opt/Prowlarr`, the `prowlarr` user/group, and (if present) the UFW rule for port 9696.
6. **Does not** uninstall apt packages — it just prints the command you'd run manually if you ever wanted to.

To also remove the apt dependencies (only if nothing else on the server uses them):

```bash
sudo apt-get remove --purge curl sqlite3 ca-certificates tar
sudo apt-get autoremove
```

⚠️ `curl` and `ca-certificates` are used by tons of things. Don't blindly purge them on a production server.

---

## Common tasks

```bash
# Start / stop / restart
sudo systemctl start prowlarr
sudo systemctl stop prowlarr
sudo systemctl restart prowlarr

# Check service state
systemctl status prowlarr

# Prowlarr auto-updates itself from the Web UI — no apt/dpkg needed.
# To update manually, just re-run the installer:
sudo ./prowlarr_installer.sh -i
```

---

## Connecting Deluge as a download client

After install, in the Prowlarr Web UI:

1. **Settings → Download Clients → + → Deluge**
2. Fill in:
   - **Host:** `localhost` (or the Deluge server's IP)
   - **Port:** `8112` (Deluge Web UI port)
   - **Password:** your Deluge Web UI password
   - **Category:** optional label (requires the Deluge **Label** plugin to be enabled)
3. Click **Test** → **Save**

Anything you "Grab" from Prowlarr's **Search** tab will now be pushed to Deluge.

---

## Troubleshooting

**Service fails to start**

```bash
journalctl -u prowlarr -e --no-pager
```

On very old end-of-life distros (Ubuntu 18.04/20.04, Debian 10/11) newer Prowlarr builds may fail due to a glibc/SQLite mismatch. The fix is documented in the [Servarr FAQ](https://wiki.servarr.com/prowlarr/faq).

**Web UI unreachable**

- Confirm the service is active: `systemctl is-active prowlarr`
- Confirm it's listening: `ss -tlnp | grep 9696`
- If using UFW: `sudo ufw status` — port 9696/tcp should be allowed
- If behind a cloud provider firewall (AWS/Azure/GCP/Hetzner), open 9696 there too

**Permission errors in `/var/lib/prowlarr`**

```bash
sudo chown -R prowlarr:prowlarr /var/lib/prowlarr /opt/Prowlarr
sudo systemctl restart prowlarr
```

**Reinstall from a clean slate**

```bash
sudo ./prowlarr_installer.sh -u   # answer 'y' to both prompts to wipe data
sudo ./prowlarr_installer.sh -i
```

---

## Uninstall doesn't remove

By design, the uninstaller leaves these alone:

- apt packages (`curl`, `sqlite3`, `ca-certificates`, `tar`)
- Deluge, Docker, or any other service on the host
- Anything in `/home/`, `/mnt/`, or your media folders
- Reverse proxy configs (nginx/caddy/traefik) — remove those manually if you had them

---

## License

This script is provided **as-is** with no warranty and no support (see the [Disclaimer](#️-disclaimer) at the top).

Prowlarr itself is GPL-3.0 licensed. See the [Prowlarr repository](https://github.com/Prowlarr/Prowlarr) for upstream license and source.
