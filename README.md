# homelab-scripts

A small collection of install / maintenance scripts for services I run in my homelab.
Mostly targeted at **Ubuntu Server LTS** with **systemd**.

Each subfolder is a standalone script with its own README and its own usage instructions.

---

## ⚠️ Disclaimer

**Use these scripts entirely at your own risk.**

- Provided **as-is**, with **no warranty** of any kind.
- Scripts run commands as **root**, install system packages, create users, write systemd units, and modify firewall rules. Review before running on any machine you care about.
- The author is **not responsible** for any damage, data loss, downtime, security issues, or other problems caused by running these scripts.
- **No support is provided.** No tickets, no guaranteed bug fixes, no response-time promises. Issues and pull requests may or may not be read.
- Always **back up your data** before running installers or uninstallers on a server you rely on.
- You are responsible for complying with the laws of your country regarding any services installed with these scripts.

See each script's own README for service-specific notes.

---

## Scripts

| Folder | Service | Description |
|--------|---------|-------------|
| [`prowlarr/`](./prowlarr) | [Prowlarr](https://github.com/Prowlarr/Prowlarr) | One-click install / uninstall / status for Prowlarr as a systemd service |

More may be added over time (Sonarr, Radarr, FlareSolverr, Deluge, etc.).

---

## Repo layout

```
homelab-scripts/
├── README.md                     ← you are here
├── .gitignore
└── prowlarr/
    ├── prowlarr_installer.sh
    └── README.md                 ← Prowlarr-specific docs
```

---

## Requirements

General baseline for everything in this repo:

- Ubuntu 22.04 / 24.04 LTS (or any Debian-based distro with systemd)
- `bash`, `sudo` access
- Internet access from the host

Script-specific requirements are listed in each folder's README.

---

## License

Scripts in this repo are provided as-is with no warranty and no support (see the [Disclaimer](#️-disclaimer) above).
Each installed service retains its own upstream license — check the linked project pages for details.
