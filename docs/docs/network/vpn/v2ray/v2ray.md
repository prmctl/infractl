

```sh

cat > /root/install-vless.sh <<'BASH'
#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

# ==============================
# Settings
# ==============================

PORT="${PORT:-443}"
SNI="${SNI:-www.microsoft.com}"
SERVER_IP="${SERVER_IP:-}"
VPN_NAME="${VPN_NAME:-VLESS-REALITY}"

CONFIG="/usr/local/etc/xray/config.json"
LINK_FILE="/root/vless-link.txt"

GREEN='\033[0;32m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

TMP_CONFIG=""
INSTALLER=""
BACKUP=""

info() {
    echo -e "${GREEN}[+] $*${NC}"
}

error() {
    echo -e "${RED}[!] $*${NC}" >&2
    exit 1
}

cleanup() {
    [[ -z "$TMP_CONFIG" ]] || rm -f "$TMP_CONFIG"
    [[ -z "$INSTALLER" ]] || rm -f "$INSTALLER"
}

trap cleanup EXIT
trap 'echo "Error at line $LINENO" >&2' ERR

clear

echo -e "${CYAN}"
echo "=========================================="
echo "     VLESS + REALITY + VISION INSTALLER"
echo "=========================================="
echo -e "${NC}"

# ==============================
# Check system
# ==============================

[[ $EUID -eq 0 ]] || error "Run this script as root"

command -v apt-get >/dev/null ||
    error "Only Debian and Ubuntu are supported"

command -v systemctl >/dev/null ||
    error "Systemd is required"

[[ "$PORT" =~ ^[0-9]+$ ]] ||
    error "Invalid port"

(( PORT >= 1 && PORT <= 65535 )) ||
    error "Invalid port"

# ==============================
# Install dependencies
# ==============================

info "Installing dependencies..."

apt-get update

DEBIAN_FRONTEND=noninteractive apt-get install -y \
    curl \
    unzip \
    openssl \
    ca-certificates \
    qrencode \
    iproute2

# ==============================
# Detect public IPv4
# ==============================

if [[ -z "$SERVER_IP" ]]; then

    info "Detecting public IPv4..."

    for URL in \
        "https://api.ipify.org" \
        "https://ipv4.icanhazip.com" \
        "https://ifconfig.me/ip"
    do
        SERVER_IP=$(curl -4fsS \
            --connect-timeout 5 \
            --max-time 10 "$URL" || true)

        SERVER_IP=$(echo "$SERVER_IP" | tr -d '[:space:]')

        if [[ "$SERVER_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
            break
        fi

        SERVER_IP=""
    done

fi

[[ "$SERVER_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] ||
    error "Could not detect IPv4. Set SERVER_IP manually."

info "Server IP: $SERVER_IP"

# ==============================
# Check port availability
# ==============================

info "Checking TCP port $PORT..."

LISTENER=$(ss -H -lntp "sport = :${PORT}")

if [[ -n "$LISTENER" ]]; then
    if echo "$LISTENER" | grep -qv '"xray"'; then
        echo "$LISTENER"
        error "Port $PORT is already in use"
    fi
fi

# ==============================
# Install Xray
# ==============================

if ! command -v xray >/dev/null 2>&1; then

    info "Installing Xray..."

    INSTALLER=$(mktemp --suffix=.sh)

    curl -fL --retry 3 \
        https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh \
        -o "$INSTALLER"

    bash "$INSTALLER" install

else
    info "Xray is already installed"
fi

command -v xray >/dev/null ||
    error "Xray installation failed"

xray version

# ==============================
# Check REALITY destination
# ==============================

info "Checking REALITY destination: $SNI"

if ! timeout 15 openssl s_client \
    -connect "${SNI}:443" \
    -servername "$SNI" \
    -tls1_3 \
    </dev/null >/dev/null 2>&1
then
    error "REALITY destination is unreachable"
fi

# ==============================
# Generate credentials
# ==============================

info "Generating UUID and REALITY keys..."

UUID=$(xray uuid)
KEYS=$(xray x25519)

PRIVATE_KEY=$(printf '%s\n' "$KEYS" | awk '
    NR==1 {print $NF}')

PUBLIC_KEY=$(printf '%s\n' "$KEYS" | awk '
    NR==2 {print $NF}')

SHORT_ID=$(openssl rand -hex 8)

[[ "$PRIVATE_KEY" =~ ^[A-Za-z0-9_-]{43}$ ]] ||
    error "Invalid private key"

[[ "$PUBLIC_KEY" =~ ^[A-Za-z0-9_-]{43}$ ]] ||
    error "Invalid public key"

[[ -n "$UUID" ]] ||
    error "UUID generation failed"

# ==============================
# Backup previous config
# ==============================

mkdir -p "$(dirname "$CONFIG")"

if [[ -f "$CONFIG" ]]; then

    BACKUP="${CONFIG}.bak.$(date +%Y%m%d-%H%M%S)"

    cp -a "$CONFIG" "$BACKUP"

    info "Backup saved: $BACKUP"
fi

# ==============================
# Create configuration
# ==============================

info "Creating Xray configuration..."

TMP_CONFIG=$(mktemp --suffix=.json)

cat > "$TMP_CONFIG" <<EOF
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "tag": "vless-reality",
      "listen": "0.0.0.0",
      "port": ${PORT},
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "${UUID}",
            "flow": "xtls-rprx-vision"
          }
        ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "raw",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "target": "${SNI}:443",
          "xver": 0,
          "serverNames": [
            "${SNI}"
          ],
          "privateKey": "${PRIVATE_KEY}",
          "shortIds": [
            "${SHORT_ID}"
          ]
        }
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "tag": "direct"
    }
  ]
}
EOF

# ==============================
# Validate configuration
# ==============================

info "Validating configuration..."

xray run -test -config "$TMP_CONFIG" ||
    error "Invalid Xray configuration"

# ==============================
# Install configuration
# ==============================

SERVICE_USER=$(systemctl show xray \
    --property=User --value)

SERVICE_USER=${SERVICE_USER:-root}

SERVICE_GROUP=$(systemctl show xray \
    --property=Group --value)

SERVICE_GROUP=${SERVICE_GROUP:-$(id -gn "$SERVICE_USER")}

install \
    -o root \
    -g "$SERVICE_GROUP" \
    -m 640 \
    "$TMP_CONFIG" "$CONFIG"

# ==============================
# Firewall
# ==============================

if command -v ufw >/dev/null 2>&1; then

    if LC_ALL=C ufw status | grep -q '^Status: active'; then

        info "Opening TCP port $PORT in UFW..."

        ufw allow "${PORT}/tcp"

    fi
fi

# ==============================
# Start service
# ==============================

restore_config() {

    if [[ -n "$BACKUP" ]]; then

        cp -a "$BACKUP" "$CONFIG"

        systemctl restart xray || true

        info "Previous configuration restored"
    fi
}

info "Starting Xray..."

if ! systemctl restart xray; then

    journalctl -u xray -n 30 --no-pager

    restore_config

    error "Xray failed to start"
fi

sleep 2

if ! systemctl is-active --quiet xray ||
   ! ss -H -lntp "sport = :${PORT}" | grep -q xray
then

    journalctl -u xray -n 30 --no-pager

    restore_config

    error "Xray is not listening on port $PORT"
fi

systemctl enable xray

# ==============================
# Generate connection link
# ==============================

LINK="vless://${UUID}@${SERVER_IP}:${PORT}?encryption=none&security=reality&sni=${SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&spx=%2F&type=tcp&flow=xtls-rprx-vision#${VPN_NAME}"

printf '%s\n' "$LINK" > "$LINK_FILE"

chmod 600 "$LINK_FILE"

# ==============================
# Final output
# ==============================

echo
echo -e "${GREEN}"
echo "=========================================="
echo "          INSTALLATION SUCCESSFUL"
echo "=========================================="
echo -e "${NC}"

echo "Server IP  : $SERVER_IP"
echo "Port       : $PORT"
echo "Protocol   : VLESS"
echo "Security   : REALITY"
echo "Flow       : xtls-rprx-vision"
echo "Transport  : TCP"
echo "SNI        : $SNI"
echo "UUID       : $UUID"
echo "Public Key : $PUBLIC_KEY"
echo "Short ID   : $SHORT_ID"
echo

echo "=============== VPN LINK ================="
echo
echo "$LINK"
echo
echo "=========================================="

echo
echo "Scan this QR code with your VPN client:"
echo

qrencode -t ANSIUTF8 "$LINK" || true

echo
echo "Link saved to: $LINK_FILE"
echo "Show link: cat $LINK_FILE"
echo "Status: systemctl status xray"
echo "Logs: journalctl -u xray -f"
echo
echo "WireGuard configuration unchanged."
echo "=========================================="

BASH

chmod +x /root/install-vless.sh
bash /root/install-vless.sh
```

install
```sh
bash /root/install-vless.sh
```

install with a specific port
```sh
PORT=8443 bash /root/install-vless.sh
```

install with a specific ip
```sh
SERVER_IP=1.2.3.4 bash /root/install-vless.sh
```

install with a change reality
```sh
SNI=www.apple.com bash /root/install-vless.sh
```

install with a name for config
```sh
VPN_NAME=Germany-VPN bash /root/install-vless.sh
```