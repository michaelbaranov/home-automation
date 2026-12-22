#!/usr/bin/env bash
# Install and harden OpenSSH on the home server. Run on the mini PC as root:
#   sudo ./scripts/setup-sshd.sh [username]
#
# - Installs openssh-server and enables it.
# - Disables password login ONLY if the target user already has an authorized key,
#   so you cannot lock yourself out.
# - Validates the config with `sshd -t` before reloading.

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

DROPIN=/etc/ssh/sshd_config.d/10-homeserver.conf
AUTH_KEYS="$(getent passwd "$TARGET_USER" | cut -d: -f6)/.ssh/authorized_keys"

echo "==> Installing openssh-server"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openssh-server
systemctl enable --now ssh

echo "==> Writing $DROPIN"
install -d -m 755 /etc/ssh/sshd_config.d
{
  echo "# Managed by scripts/setup-sshd.sh"
  echo "PermitRootLogin no"
  echo "PubkeyAuthentication yes"
  if [[ -s "$AUTH_KEYS" ]]; then
    echo "PasswordAuthentication no"
    echo "KbdInteractiveAuthentication no"
  else
    echo "# No authorized_keys for $TARGET_USER yet: password login left enabled."
  fi
} > "$DROPIN"

echo "==> Validating sshd config"
if ! sshd -t; then
  echo "sshd config is invalid; removing $DROPIN" >&2
  rm -f "$DROPIN"
  exit 1
fi

systemctl reload ssh

if [[ -s "$AUTH_KEYS" ]]; then
  echo "Password login disabled. Test from the laptop before closing this session:"
  echo "  ssh -i ~/.ssh/homeserver_ed25519 $TARGET_USER@<server-ip> 'echo ok'"
else
  echo "No key found at $AUTH_KEYS."
  echo "Copy your key from the laptop (ssh-copy-id), then re-run this script to disable passwords."
fi

echo "Server IPs:"
ip -br -4 addr show | awk '$1 != "lo" {print "  " $1, $3}'
