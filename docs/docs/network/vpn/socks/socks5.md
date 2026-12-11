# Temporary SOCKS5 & SSH Tunnel

## 1. SSH SOCKS5

### Foreground

```sh
ssh -N -D 127.0.0.1:1080 root@185.194.189.78
```

### Background

```sh
ssh -fNT -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -D 127.0.0.1:1080 root@185.194.189.78
```

### Test

```sh
curl --proxy socks5h://127.0.0.1:1080 https://api.ipify.org
```

### Set Proxy Environment

```sh
export ALL_PROXY=socks5h://127.0.0.1:1080
export all_proxy=$ALL_PROXY
```

### APT Temporary Proxy

```sh
sudo tee /etc/apt/apt.conf.d/99-temp-proxy >/dev/null <<'EOF'
Acquire::http::Proxy "socks5h://127.0.0.1:1080/";
Acquire::https::Proxy "socks5h://127.0.0.1:1080/";
EOF

sudo apt update
```

### Cleanup

```sh
unset ALL_PROXY all_proxy
sudo rm -f /etc/apt/apt.conf.d/99-temp-proxy
pkill -f 'ssh.*127.0.0.1:1080.*root@185.194.190.139'
```

## 2. SSHuttle — Transparent Tunnel

### Install

```sh
sudo apt install sshuttle -y
```

### Foreground

```sh
sudo sshuttle --dns -r root@185.194.190.139 0.0.0.0/0 -x 185.194.190.139/32
```

### Background

```sh
sudo sshuttle --daemon --pidfile /run/sshuttle.pid --dns -r root@185.194.190.139 0.0.0.0/0 -x 185.194.190.139/32
```

### Test

```sh
curl -4 https://api.ipify.org
curl -4 -I https://download.docker.com
```

### Install Docker

```sh
curl -4 -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
```

### Test Docker

```sh
sudo docker pull hello-world
sudo docker run --rm hello-world
```

### Stop Foreground

Press `Ctrl+C`.

### Stop Background

```sh
sudo kill "$(sudo cat /run/sshuttle.pid)"
```

### Verify Cleanup

```sh
curl -4 https://api.ipify.org
```

# ‌Browser SOCKS5 & SSH Tunnel

## Firefox

## Chrome