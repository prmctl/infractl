

# Installation

```sh
vim /root/install-wireguard.sh
```

```sh

#!/bin/sh

set -eu

# ==========================================
# WireGuard Automated Installation
# OS: Debian / Ubuntu
# Client: Android / iOS / Linux / Windows
# ==========================================

WG_IF="wg0"
WG_PORT="51820"
WG_NET="10.66.66.0/24"
WG_SERVER="10.66.66.1/24"
WG_CLIENT="10.66.66.2/32"
CLIENT_NAME="android"
CLIENT_CONFIG="/root/${CLIENT_NAME}.conf"
SERVER_CONFIG="/etc/wireguard/${WG_IF}.conf"

# Check root privileges
if [ "$(id -u)" -ne 0 ]; then
    echo "[ERROR] Run this script as root."
    exit 1
fi

# Check existing configuration
if [ -e "$SERVER_CONFIG" ] || [ -e "$CLIENT_CONFIG" ]; then
    echo "[ERROR] Configuration already exists."
    echo "Installation aborted to prevent overwrite."
    exit 1
fi

# Check operating system
if ! command -v apt-get >/dev/null 2>&1; then
    echo "[ERROR] Only Debian/Ubuntu are supported."
    exit 1
fi

# Install dependencies
echo "[INFO] Installing packages..."

export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y \
    wireguard \
    wireguard-tools \
    iptables \
    iproute2 \
    qrencode \
    curl \
    ca-certificates

# Detect outgoing network interface
echo "[INFO] Detecting network interface..."

WAN_IF=$(ip -4 route get 1.1.1.1 | \
    awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')

if [ -z "$WAN_IF" ]; then
    echo "[ERROR] Could not detect network interface."
    exit 1
fi

# Detect public IPv4
PUBLIC_IP=$(curl -4fsS --max-time 15 \
    https://api.ipify.org || true)

echo ""
echo "Detected interface: $WAN_IF"
echo "Detected public IP: $PUBLIC_IP"
echo ""

printf "Server public IPv4 or hostname [%s]: " "$PUBLIC_IP"
read -r ENDPOINT

ENDPOINT="${ENDPOINT:-$PUBLIC_IP}"

if [ -z "$ENDPOINT" ]; then
    echo "[ERROR] Server endpoint is required."
    exit 1
fi

# Secure configuration directory
umask 077

mkdir -p /etc/wireguard
chmod 700 /etc/wireguard

# Generate WireGuard keys
echo "[INFO] Generating cryptographic keys..."

SERVER_PRIVATE=$(wg genkey)
SERVER_PUBLIC=$(printf '%s\n' "$SERVER_PRIVATE" | wg pubkey)

CLIENT_PRIVATE=$(wg genkey)
CLIENT_PUBLIC=$(printf '%s\n' "$CLIENT_PRIVATE" | wg pubkey)

PSK=$(wg genpsk)

# Enable IPv4 forwarding
echo "[INFO] Enabling IPv4 forwarding..."

cat > /etc/sysctl.d/99-wireguard.conf <<EOF
net.ipv4.ip_forward = 1
EOF

sysctl -p /etc/sysctl.d/99-wireguard.conf

# Create server configuration
echo "[INFO] Creating server configuration..."

cat > "$SERVER_CONFIG" <<EOF
[Interface]
Address = $WG_SERVER
ListenPort = $WG_PORT
PrivateKey = $SERVER_PRIVATE

PostUp = iptables -I INPUT -p udp --dport $WG_PORT -j ACCEPT
PostUp = iptables -I FORWARD -i %i -o $WAN_IF -s $WG_NET -j ACCEPT
PostUp = iptables -I FORWARD -i $WAN_IF -o %i -d $WG_NET -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
PostUp = iptables -t nat -A POSTROUTING -s $WG_NET -o $WAN_IF -j MASQUERADE

PostDown = iptables -D INPUT -p udp --dport $WG_PORT -j ACCEPT
PostDown = iptables -D FORWARD -i %i -o $WAN_IF -s $WG_NET -j ACCEPT
PostDown = iptables -D FORWARD -i $WAN_IF -o %i -d $WG_NET -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
PostDown = iptables -t nat -D POSTROUTING -s $WG_NET -o $WAN_IF -j MASQUERADE

[Peer]
# $CLIENT_NAME
PublicKey = $CLIENT_PUBLIC
PresharedKey = $PSK
AllowedIPs = $WG_CLIENT
EOF

# Create client configuration
echo "[INFO] Creating client configuration..."

cat > "$CLIENT_CONFIG" <<EOF
[Interface]
PrivateKey = $CLIENT_PRIVATE
Address = $WG_CLIENT
DNS = 1.1.1.1, 1.0.0.1

[Peer]
PublicKey = $SERVER_PUBLIC
PresharedKey = $PSK
Endpoint = $ENDPOINT:$WG_PORT
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
EOF

# Secure configuration files
chmod 600 "$SERVER_CONFIG"
chmod 600 "$CLIENT_CONFIG"

# Remove temporary key variables
unset SERVER_PRIVATE CLIENT_PRIVATE PSK

# Enable and start WireGuard
echo "[INFO] Starting WireGuard service..."

systemctl enable "wg-quick@$WG_IF"

if ! systemctl start "wg-quick@$WG_IF"; then
    echo "[ERROR] WireGuard service failed."
    journalctl -u "wg-quick@$WG_IF" -n 30 --no-pager
    exit 1
fi

# Verify service
if ! systemctl is-active --quiet "wg-quick@$WG_IF"; then
    echo "[ERROR] WireGuard is not active."
    exit 1
fi

# Display installation summary
echo ""
echo "=========================================="
echo " WireGuard installed successfully"
echo "=========================================="
echo " Endpoint       : $ENDPOINT:$WG_PORT"
echo " Protocol       : UDP"
echo " Interface      : $WG_IF"
echo " WAN Interface  : $WAN_IF"
echo " VPN Network    : $WG_NET"
echo " Server Config  : $SERVER_CONFIG"
echo " Client Config  : $CLIENT_CONFIG"
echo "=========================================="
echo ""
echo "Scan this QR code using WireGuard Android:"
echo ""

qrencode -t ansiutf8 < "$CLIENT_CONFIG"

echo ""
echo "[INFO] WireGuard status:"
wg show

echo ""
echo "[WARNING] Keep the client configuration"
echo "and QR code private."
echo ""
echo "[INFO] Installation completed."
```

Check Syntax
```sh
sh -n /root/install-wireguard.sh
```

Set Permission 
```sh
chmod 700 /root/install-wireguard.sh
```

Run
```sh
sh /root/install-wireguard.sh
```

# Usage

show qr code
```sh
qrencode -t ansiutf8 < /root/android.conf
```

show last handshack
```sh
wg show wg0 latest-handshakes
```

trafic usage
```sh
wg show wg0 transfer
```


# Linux Connection

## Install Client
Debian
```sh
sudo apt update
```
```sh
sudo apt install -y wireguard resolvconf
```

REHL
```sh
sudo dnf install wireguard-tools
```

Arch
```sh
sudo pacman -S wireguard-tools
```

## Transfer Config From Server To Client

```sh
scp -i ~/.ssh/id_rsa root@SERVER_IP:/root/linux.conf ~/linux.conf
```
```sh
sudo install -m 600 ~/linux.conf /etc/wireguard/socks.conf
```

```sh
rm ~/linux.conf
```

## Conect And Disconnect

connect
```sh
sudo wg-quick up socks
```

disconnect
```sh
sudo wg-quick down socks
```


```sh
sudo wg show
```

## Alias
```sh
alias vpn-on='sudo wg-quick up socks'
alias vpn-off='sudo wg-quick down socks'
```
```sh
vpn-on
```