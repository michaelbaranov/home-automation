# Docker setup

## Install

Clone the repo on the mini PC, then:

```bash
sudo ./scripts/install-docker.sh mb
```

Log out and back in after it finishes (required for group membership).  
Test: `docker run --rm hello-world`

---

## What the script does

### 1. Removes old installs

Purges `docker.io` (Ubuntu package), snap Docker, and any previous official install so there are no conflicting binaries.

### 2. Official Docker Engine from download.docker.com

The Ubuntu `docker.io` package lags by months on security releases. The official repo tracks upstream exactly.

Packages installed: `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin`, `docker-compose-plugin`.

### 3. Daemon hardening (`/etc/docker/daemon.json`)

| Option | Value | Why |
|---|---|---|
| `log-driver` / `log-opts` | json-file, 10 MB × 3 | Prevents disk fill from noisy containers |
| `live-restore` | true | Containers keep running when daemon is updated/restarted |
| `userland-proxy` | false | iptables DNAT instead of a Go proxy; smaller attack surface |
| `no-new-privileges` | true | Container processes cannot gain privileges via setuid/setgid binaries |
| `icc` | false | Default-bridge containers cannot talk to each other unless explicitly networked |
| `userns-remap` | `"default"` | Container root maps to unprivileged host UID `dockremap`; a compromised container cannot write to host files owned by real users |

**Not included and why:**

- `iptables: false` — would break Docker networking entirely; use the `DOCKER-USER` chain instead (see below).

### `userns-remap` and Home Assistant

`userns-remap: "default"` applies to all containers globally. Home Assistant can opt out per-container using `userns_mode: "host"` in its compose file — this is only needed if HA requires direct hardware access via a USB adapter (Zigbee stick, Z-Wave dongle).

For the current setup (Deye inverter over the network, cameras over the network) HA does **not** need `privileged: true` or `userns_mode: "host"`. Both are removed.

If you later add a USB Zigbee stick, uncomment the two lines in `home-assistant/docker-compose.yaml`:

```yaml
userns_mode: "host"
devices:
  - /dev/ttyUSB0:/dev/ttyUSB0
```

This gives HA the hardware access it needs while every other container on the host keeps user-namespace isolation.

### 4. User in `docker` group

Membership in `docker` is equivalent to passwordless root (a user can mount `/etc/shadow`, run `--privileged`, etc.).  On a single-user home server this is an acceptable tradeoff for convenience, but keep it to trusted accounts only.

### 5. UFW + Docker iptables bypass (critical)

**The problem:** Docker adds rules to the `FORWARD` chain at a higher priority than UFW, so `ufw deny` rules do **not** block traffic to published container ports.  A container with `-p 8080:80` is reachable from the internet even if UFW says otherwise.

**The fix:** Docker provides the `DOCKER-USER` chain specifically for user-managed rules. Rules there run before Docker's own rules and survive daemon restart.

The script adds:
1. Accept from LAN (`192.168.1.0/24`) — all LAN devices can reach published ports.
2. Accept established/related return traffic.
3. Drop everything else — internet traffic arriving at published ports is silently dropped.

Rules are persisted with `iptables-persistent` / `netfilter-persistent save`.

If your LAN subnet is different, edit the `LAN_CIDR` variable in the script before running.

---

## Compose conventions

Each service lives in its own directory with a `docker-compose.yaml`.  
Run from that directory: `docker compose up -d`.

Security defaults to apply in compose files for non-privileged services:

```yaml
security_opt:
  - no-new-privileges:true
cap_drop:
  - ALL
read_only: true        # add tmpfs mounts as needed
tmpfs:
  - /tmp
```

Home Assistant is an exception: it needs `privileged: true` and `network_mode: host` for USB/Zigbee adapters and mDNS.

---

## Updating Docker

```bash
sudo apt-get update && sudo apt-get install --only-upgrade docker-ce docker-ce-cli containerd.io
```

`live-restore: true` means containers are not restarted when the daemon upgrades.
