#!/usr/bin/env bash
# Install Docker Engine from the official Docker repository and harden the daemon.
# Run on the mini PC as root:  sudo ./scripts/install-docker.sh [username]
#
# What this does:
#   1. Removes any existing Docker installs (snap, ubuntu packages, old docker.io)
#   2. Installs Docker Engine + Compose plugin from download.docker.com
#   3. Writes /etc/docker/daemon.json with security hardening
#   4. Adds the target user to the docker group
#   5. Applies UFW rules so Docker cannot bypass the firewall (critical)

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo $0 [username]" >&2
  exit 1
fi

TARGET_USER="${1:-${SUDO_USER:-}}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
  echo "Pass the non-root login user as the first argument." >&2
  exit 1
fi
if ! id "$TARGET_USER" &>/dev/null; then
  echo "User '$TARGET_USER' does not exist." >&2
  exit 1
fi

###############################################################################
# 1. Remove old installs
###############################################################################
echo "==> Removing old Docker installs"

# Snap install
if snap list docker &>/dev/null 2>&1; then
  snap remove --purge docker
fi

# Ubuntu/Debian packages that conflict with the official repo
apt-get remove -y -qq \
  docker docker-engine docker.io containerd runc \
  docker-compose docker-doc podman-docker 2>/dev/null || true

# Official packages from a previous run (purge so daemon.json is regenerated)
apt-get purge -y -qq \
  docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin 2>/dev/null || true

# Remove leftover runtime data only if no containers are running
if docker info &>/dev/null 2>&1; then
  echo "  Warning: Docker is running. Skipping /var/lib/docker cleanup."
else
  rm -rf /var/lib/docker /var/lib/containerd
fi

###############################################################################
# 2. Install Docker Engine from download.docker.com
###############################################################################
echo "==> Installing prerequisites"
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg

echo "==> Adding Docker GPG key and apt source"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  > /etc/apt/sources.list.d/docker.list

echo "==> Installing Docker Engine and Compose plugin"
apt-get update -qq
apt-get install -y -qq \
  docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin

###############################################################################
# 3. Daemon hardening  (/etc/docker/daemon.json)
###############################################################################
echo "==> Writing /etc/docker/daemon.json"

# Back up any existing config
[[ -f /etc/docker/daemon.json ]] && cp /etc/docker/daemon.json /etc/docker/daemon.json.bak

mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'JSON'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "live-restore": true,
  "userland-proxy": false,
  "no-new-privileges": true,
  "icc": false,
  "userns-remap": "default"
}
JSON

# Notes on options chosen:
#   log-driver/log-opts  – cap per-container log to 30 MB total; prevents disk fill
#   live-restore         – containers keep running when the daemon is restarted/upgraded
#   userland-proxy false – use iptables DNAT instead of a Go proxy; smaller attack surface
#   no-new-privileges    – container processes cannot gain privileges via setuid/setgid
#   icc false            – containers on the default bridge cannot talk to each other;
#                          explicit --link or shared user-defined network required
#   userns-remap default – container root maps to unprivileged host UID (dockremap);
#                          Home Assistant opts out per-container with userns_mode: "host"
#                          if it ever needs a USB device (Zigbee stick etc.)
#
# NOT included (and why):
#   iptables: false      – would break Docker networking entirely; use DOCKER-USER instead

###############################################################################
# 4. Add user to docker group
###############################################################################
echo "==> Adding $TARGET_USER to the docker group"
usermod -aG docker "$TARGET_USER"
echo "  Note: docker group = effective root access. Only trusted users should be members."

###############################################################################
# 5. UFW rules – prevent Docker from bypassing the firewall
###############################################################################
# Docker inserts rules into the FORWARD chain before UFW sees them, so UFW
# alone does NOT block traffic to published container ports.  The DOCKER-USER
# chain is the official hook point: rules there are evaluated before Docker's
# own rules and are never overwritten on daemon restart.
#
# Strategy here: allow traffic from the LAN and from containers themselves,
# drop everything else reaching published ports.

echo "==> Configuring UFW"
ufw --force enable

# Allow SSH before anything else so we cannot lock ourselves out
ufw allow in on any to any port 22 proto tcp comment "SSH"

# Allow established/related traffic from containers back out
ufw allow in on docker0
ufw allow in on br-+   # user-defined bridge networks (br-xxxxxxxx)

# DOCKER-USER iptables rules: allow LAN, drop everything else
# Adjust 192.168.1.0/24 if your LAN uses a different subnet.
LAN_CIDR="192.168.1.0/24"

# Flush existing DOCKER-USER rules first
iptables -F DOCKER-USER 2>/dev/null || true

# 1. Allow traffic from the LAN to reach published container ports
iptables -I DOCKER-USER -s "$LAN_CIDR" -j ACCEPT
# 2. Allow return traffic from containers
iptables -I DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
# 3. Drop everything else (e.g. internet traffic if port-forwarded by mistake)
iptables -A DOCKER-USER -j DROP

# Persist iptables rules across reboots via iptables-persistent
apt-get install -y -qq iptables-persistent
netfilter-persistent save

echo "==> Starting and enabling Docker"
systemctl enable --now docker

echo ""
echo "Done. Docker $(docker version --format '{{.Server.Version}}') installed."
echo ""
echo "IMPORTANT: log out and back in as $TARGET_USER for group membership to take effect,"
echo "then verify with: docker run --rm hello-world"
