# SSH Proxy Runbook


##  Create a dedicated SSH identity

Run the first block on the client. Set the VPS address and username. Run the user creation block on the VPS. Copy the client public key into the VPS authorized_keys file using the restricted key format below. Preserve existing keys.

```bash
# Set VPS connection details
REMOTE_HOST=185.194.189.82
REMOTE_USER=proxy-tunnel
LOCAL_USER=$(id -un)
LOCAL_HOME=$(getent passwd "$LOCAL_USER" | cut -d: -f6)
KEY="$LOCAL_HOME/.ssh/proxy_tunnel"
mkdir -p "$LOCAL_HOME/.ssh"
chmod 700 "$LOCAL_HOME/.ssh"
# If the key already exists, reuse it; do not overwrite it.
[ -f "$KEY" ] || ssh-keygen -t ed25519 -f "$KEY" -C "$(hostname)-proxy-tunnel" -N ''
```

```bash
# On the VPS (proxy server)
sudo adduser --disabled-password --gecos '' proxy-tunnel
sudo install -d -m 700 -o proxy-tunnel -g proxy-tunnel /home/proxy-tunnel/.ssh
```

```bash
# On the client
cat "$KEY.pub"
```

```text
restrict,port-forwarding,command="/bin/false" ssh-ed25519 AAAA... comment
```

```bash
# On the VPS: edit authorized_keys and add the restricted key above
sudoedit /home/proxy-tunnel/.ssh/authorized_keys
sudo chown proxy-tunnel:proxy-tunnel /home/proxy-tunnel/.ssh/authorized_keys
sudo chmod 600 /home/proxy-tunnel/.ssh/authorized_keys
```

##  Test the SOCKS5 tunnel

Run SSH on the client, verify the VPS host fingerprint, then test in a second terminal. Stop the test tunnel with Ctrl+C before proceeding.

```bash
ssh -N -T -D 127.0.0.1:1080 -i "$KEY" -o IdentitiesOnly=yes -o ExitOnForwardFailure=yes "$REMOTE_USER@$REMOTE_HOST"
```

```bash
ss -lntp | grep ':1080'
curl --noproxy '' --proxy socks5h://127.0.0.1:1080 \
  --connect-timeout 10 --max-time 20 -fsS https://api.ipify.org; echo
```

##  Install the systemd service

Run on the client in the same shell as step 3.

```bash
sudo tee /etc/systemd/system/ssh-proxy.service >/dev/null <<EOF_UNIT
[Unit]
Description=Persistent SSH SOCKS5 Proxy
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
Type=simple
User=$LOCAL_USER
ExecStart=/usr/bin/ssh -N -T -D 127.0.0.1:1080 -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 $REMOTE_USER@$REMOTE_HOST
Restart=always
RestartSec=5
NoNewPrivileges=yes
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
EOF_UNIT
sudo systemd-analyze verify /etc/systemd/system/ssh-proxy.service
sudo systemctl daemon-reload
sudo systemctl enable --now ssh-proxy
systemctl status ssh-proxy --no-pager
```

```bash
curl --noproxy '' -x socks5h://127.0.0.1:1080 -fsS https://api.ipify.org; echo
```

##  Install and configure Privoxy

Back up existing Privoxy settings. The following replaces its configuration.

```bash
sudo apt -o Acquire::http::Proxy=socks5h://127.0.0.1:1080 \
         -o Acquire::https::Proxy=socks5h://127.0.0.1:1080 update
sudo apt -o Acquire::http::Proxy=socks5h://127.0.0.1:1080 \
         -o Acquire::https::Proxy=socks5h://127.0.0.1:1080 install -y privoxy
sudo cp -an /etc/privoxy/config /etc/privoxy/config.bak
sudo tee /etc/privoxy/config >/dev/null <<'EOF_CONFIG'
confdir /etc/privoxy
logdir /var/log/privoxy
listen-address 127.0.0.1:8118
forward-socks5 / 127.0.0.1:1080 .
toggle 1
enable-remote-toggle 0
enable-remote-http-toggle 0
enable-edit-actions 0
EOF_CONFIG
sudo systemctl enable privoxy
sudo systemctl restart privoxy
curl --noproxy '' -x http://127.0.0.1:8118 -fsS https://api.ipify.org; echo
```

##  Install the global proxy command

```bash
sudo tee /usr/local/bin/proxy >/dev/null <<'EOF_PROXY'
#!/bin/bash
set -e
if [ "$#" -eq 0 ]; then
    echo 'Usage: proxy <command> [arguments...]' >&2
    exit 1
fi
if [ "$1" = sudo ]; then
    shift
    exec sudo /usr/local/bin/proxy "$@"
fi
P=http://127.0.0.1:8118
N=localhost,127.0.0.1,::1
export http_proxy="$P" https_proxy="$P" all_proxy="$P"
export HTTP_PROXY="$P" HTTPS_PROXY="$P" ALL_PROXY="$P"
export no_proxy="$N" NO_PROXY="$N"
exec "$@"
EOF_PROXY
sudo chmod 755 /usr/local/bin/proxy
```

##  Install the download command

```bash
sudo tee /usr/local/bin/download >/dev/null <<'EOF_DOWNLOAD'
#!/bin/bash
exec curl --retry 10 --retry-delay 5 -fL -C - -O "$@"
EOF_DOWNLOAD
sudo chmod 755 /usr/local/bin/download
```

##  Clean up old shell settings (migration only)

Migration only: remove old proxy functions, aliases and exports from .bashrc before sourcing it.

```bash
cp -a ~/.bashrc ~/.bashrc.proxy-backup
vim ~/.bashrc
```

```bash
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY no_proxy NO_PROXY
unset -f proxyon proxyoff proxystatus 2>/dev/null || true
unalias download curlproxy myip directip proxyip 2>/dev/null || true
source ~/.bashrc
hash -r
type -a proxy download
env | grep -i proxy
```

##  Daily commands

```bash
# Direct (assuming no other proxy configuration)
curl https://api.ipify.org; echo
wget URL
download URL
sudo apt update

# Via proxy
proxy curl -fsS https://api.ipify.org; echo
proxy wget URL
proxy download URL
proxy sudo apt update
proxy sudo apt install PACKAGE
proxy git clone URL
proxy terraform init
proxy pip install PACKAGE
proxy ansible-galaxy install ROLE
```

```bash
proxy sudo apt install -y tmux
tmux new -s downloads
# Inside tmux:
cd /opt/os
proxy download URL
# Detach: Ctrl+B, then D
# Reattach:
tmux attach -t downloads
```

##  Docker: optional selective image transfer

Optional: Docker daemon pulls do not inherit CLI proxy variables. This alternative is not yet tested.

```bash
proxy sudo apt install -y skopeo
proxy sudo skopeo copy docker://docker.io/library/alpine:latest docker-daemon:alpine:latest
sudo docker image ls
```

##  Service management and diagnostics

```bash
sudo systemctl start ssh-proxy privoxy
sudo systemctl stop privoxy ssh-proxy
sudo systemctl restart ssh-proxy privoxy
systemctl status ssh-proxy privoxy --no-pager
systemctl is-enabled ssh-proxy privoxy
sudo journalctl -u ssh-proxy -u privoxy -n 100 --no-pager
sudo journalctl -u ssh-proxy -u privoxy -f
sudo ss -lntp | grep -E ':1080|:8118'
```

| Symptom                             | Action                                                                |
|-------------------------------------|-----------------------------------------------------------------------|
| Connection refused :1080            | Check ssh-proxy status and journal; verify port and SSH connectivity. |
| Permission denied (publickey)       | Check identity path, ownership, authorized_keys and SSH policy.       |
| Host key verification failed        | Verify VPS fingerprint out of band; do not disable verification.      |
| Address already in use              | Identify listener with ss; stop only the known conflicting tunnel.    |
| HTTP proxy fails but SOCKS works    | Check Privoxy configuration and logs.                                 |
| Direct access fails but proxy works | Check normal routing, DNS and firewall separately.                    |
| APT ignores proxy                   | Inspect apt-config dump for explicit proxy overrides.                 |

##  Acceptance tests

Expected: both services active and enabled, VPS egress IP, successful APT update, no global proxy variables.

```bash
systemctl is-active ssh-proxy privoxy
systemctl is-enabled ssh-proxy privoxy
curl --noproxy '' -x socks5h://127.0.0.1:1080 -fsS https://api.ipify.org; echo
proxy curl -fsS https://api.ipify.org; echo
proxy wget -qO- https://api.ipify.org; echo
proxy sudo apt update
env | grep -i proxy
```

##  Rollback

Restore the backup only if it exists. Remove the dedicated VPS key when no longer needed.

```bash
sudo systemctl disable --now privoxy ssh-proxy
sudo rm /etc/systemd/system/ssh-proxy.service
sudo systemctl daemon-reload
sudo rm /usr/local/bin/proxy /usr/local/bin/download
# Restore Privoxy configuration if needed:
sudo cp -a /etc/privoxy/config.bak /etc/privoxy/config
```

##  Validation record

Validated: SOCKS5, Privoxy, systemd, proxy wrapper and APT. Not yet tested: restricted VPS user, automatic recovery, reboot and Docker.
