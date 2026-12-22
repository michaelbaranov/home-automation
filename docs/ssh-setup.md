# SSH access to the GMK mini PC

Goal: manage the server from the laptop over SSH with key-based login only, and reach it on the LAN.

Assumes the server runs Ubuntu Server (or Debian). If it runs another OS, the package and service names may differ.

## 1. Install and start OpenSSH on the server

On the mini PC (keyboard and monitor attached):

```bash
sudo apt update
sudo apt install -y openssh-server
sudo systemctl enable --now ssh
ip -br a          # note the Wi-Fi address, e.g. 192.168.1.50
```

Or run the helper script from this repo after cloning it there:

```bash
sudo ./scripts/setup-sshd.sh
```

## 2. Give the server a stable address

Pick one:

- **Router (recommended):** create a DHCP reservation for the mini PC's MAC address so its IP never changes.
- **Hostname:** the box announces `<hostname>.local` via mDNS (Avahi). Install `avahi-daemon` if it's missing.

## 3. Create an SSH key on the laptop

Skip this if you already have a key you use for servers.

```bash
ssh-keygen -t ed25519 -C "laptop-homeserver" -f ~/.ssh/homeserver_ed25519
```

## 4. Copy the public key to the server

From the laptop, while password login still works:

```bash
ssh-copy-id -i ~/.ssh/homeserver_ed25519.pub <user>@<server-ip>
```

Verify key login before going further:

```bash
ssh -i ~/.ssh/homeserver_ed25519 <user>@<server-ip> 'echo ok'
```

## 5. Add a host alias on the laptop

Append the block from [`ssh/config.example`](../ssh/config.example) to `~/.ssh/config`, edit the values, then:

```bash
ssh homeserver
```

## 6. Disable password login (after step 4 works)

`scripts/setup-sshd.sh` does this only if it finds an authorized key for the user, so it won't lock you out. Manual equivalent: a drop-in file, then validate before reloading.

```bash
sudo tee /etc/ssh/sshd_config.d/10-homeserver.conf >/dev/null <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
EOF
sudo sshd -t && sudo systemctl reload ssh
```

Keep the current SSH session open while testing a second login, so a mistake can be fixed.

## 7. Firewall (optional, recommended)

```bash
sudo ufw allow from 192.168.1.0/24 to any port 22 proto tcp   # adjust to your LAN subnet
sudo ufw enable
```

SSH is reachable only from the LAN. Do not forward port 22 on the router.

## Later: browser UIs

Home Assistant will listen on port 8123 on the server. From the laptop use `http://homeserver.local:8123` or `http://<server-ip>:8123`. Nothing else needs to be exposed.
