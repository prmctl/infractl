# Docker Production Installation Runbook

**Target:** Ubuntu Server 22.04 / 24.04 LTS — standalone, rootful Docker.

Run all commands on the target Docker host.

## 1. Prepare the Host

```bash
sudo apt update
sudo apt install -y ca-certificates curl
```

Apply OS security updates during an approved maintenance window.

## 2. Remove Conflicting Packages

On a fresh host only, remove conflicting packages. On existing hosts, review dependencies and back up workloads first.

```bash
for pkg in docker.io docker-compose docker-compose-v2 docker-doc podman-docker containerd runc; do
  sudo apt remove "$pkg"
done
```

## 3. Add the Official Docker Repository

```bash
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF2
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF2

sudo apt update
```

## 4. Install Docker Engine and Compose

```bash
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker containerd
```

For controlled deployments, select approved package versions before installation:

```bash
apt list --all-versions docker-ce
```

## 5. Configure the Docker Daemon

```bash
sudo mkdir -p /etc/docker
sudo nano /etc/docker/daemon.json
```

Merge the following settings into any existing configuration:

```json
{
  "live-restore": true,
  "log-driver": "local",
  "log-opts": {
    "max-size": "20m",
    "max-file": "5",
    "compress": "true"
  },
  "no-new-privileges": true
}
```

Validate and apply during a maintenance window:

```bash
sudo dockerd --validate --config-file=/etc/docker/daemon.json
sudo systemctl restart docker
```

Existing containers must be recreated to inherit new logging defaults. Live restore does not guarantee zero downtime.

## 6. Verify Installation

```bash
sudo systemctl is-active docker containerd
sudo docker version
sudo docker compose version
sudo docker info
sudo docker run --rm hello-world
```

## 7. Security and Networking

- Use `sudo` for Docker administration. Membership in the `docker` group grants root-equivalent access.
- Never expose the unauthenticated Docker API on TCP 2375.
- Restrict published ports using a Docker-compatible firewall or upstream firewall. UFW alone is insufficient for published Docker ports.
- Bind private services to loopback or the required private interface. Do not publish database ports unnecessarily.
- Use non-root containers, drop unnecessary capabilities, and avoid privileged mode.

## 8. Deployment Directory

```bash
sudo mkdir -p /opt/docker/stacks
```

Keep each application in its own directory with a `compose.yaml`. Protect secrets and exclude them from Git.

## 9. Production Compose Requirements

- Pin approved image versions or digests.
- Configure restart policies and health checks.
- Set CPU, memory, and PID limits based on workload requirements.
- Use persistent volumes for application data.
- Use TLS for public services.

Validate and deploy from the application directory:

```bash
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
```

## 10. Monitoring and Maintenance

```bash
sudo docker ps -a
sudo docker stats --no-stream
sudo docker system df
sudo journalctl -u docker --since today
```

- Register the host with the central Portainer server: `https://192.168.1.10:9443`.
- Restrict standard Agent TCP port 9001 to the management server and use matching Server/Agent versions and a shared secret.
- Back up persistent data and deployment configuration off-host; test restoration.
- Schedule security updates and test upgrades before production rollout.
- Do not automate volume pruning on production hosts.

