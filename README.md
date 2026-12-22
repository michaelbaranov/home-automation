# home-automation

Configuration and notes for the home server (GMK NucBox N150 mini PC, 16 GB RAM, 512 GB SSD).

## Planned services

| Service | Purpose | Status |
|---|---|---|
| Home Assistant | Automate Deye solar inverter, Zigbee and Wi-Fi devices | compose stub in `home-assistant/` |
| Camera image classification | Object/person detection for surveillance cameras | planned |
| Torrent client | Downloads | planned |
| Archive disks | Storage for archive data | planned |

## Layout

```
docs/       setup guides (SSH, storage, networking)
ssh/        client-side SSH config examples (laptop)
scripts/    helper scripts run on the server
home-assistant/  Docker Compose stack for Home Assistant
```

## Access

- SSH from laptop: see [docs/ssh-setup.md](docs/ssh-setup.md)
- Web UIs (Home Assistant, etc.): browser at `http://<server-ip>:<port>` from the LAN

## Conventions

- Secrets (Wi-Fi passwords, API tokens, Deye credentials) never go in git. Keep them in `secrets/` (git-ignored) or in the service's own config directory.
- Each service lives in its own folder with its own `docker-compose.yaml`.
- Runtime data (databases, media, downloads) stays out of git; see `.gitignore`.
