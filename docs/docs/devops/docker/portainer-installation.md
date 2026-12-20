# Portainer Production Runbook

## 1. Scope

- Docker Standalone on Ubuntu 22.04/24.04 LTS
- Portainer CE Server: `192.168.1.10`
- Portainer Agent: `192.168.1.4`
- Docker Engine and Compose V2 must already be installed.
- Use the same supported, security-patched Portainer version on the server and agents. The examples use the existing deployment version, `2.39.0`; verify it before a new installation.

## 2. Install Portainer Server (192.168.1.10)

```bash
sudo mkdir -p /opt/docker/portainer
```

```bash
cd /opt/docker/portainer
```

For a new installation only, generate the shared secret. Do not overwrite an existing `.env`.

```bash
sudo sh -c 'umask 077; set -C; printf "PORTAINER_VERSION=2.39.0\nBIND_IP=192.168.1.10\nAGENT_SECRET=%s\n" "$(openssl rand -hex 32)" > .env'
```
**BIND_IP = target server ip**

Create `compose.yaml`:

```yaml
services:
  portainer:
    image: portainer/portainer-ce:${PORTAINER_VERSION}
    container_name: portainer
    restart: always
    ports:
      - "${BIND_IP}:9443:9443"
    environment:
      AGENT_SECRET: ${AGENT_SECRET:?required}
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - portainer_data:/data
    security_opt:
      - no-new-privileges:true
    logging:
      driver: local
      options:
        max-size: "20m"
        max-file: "5"
volumes:
  portainer_data:
    name: portainer_data
networks:
  default:
    name: portainer_network
```

```sh
sudo docker compose config --quiet
```
```sh
sudo docker compose pull
```
```sh
sudo docker compose up -d
```
```sh
sudo docker compose ps
```

```sh
curl -k --fail https://192.168.1.10:9443/api/status
```

Open `https://192.168.1.10:9443` and create the administrator account. Use a trusted TLS certificate for production; `curl -k` is for initial diagnostics only.

## 3. Install Portainer Agent (192.168.1.4)

On the central server, retrieve the existing version and secret privately:

```sh
sudo grep -E '^(AGENT_SECRET|PORTAINER_VERSION)=' /opt/docker/portainer/.env
```

On the agent host:

```sh
sudo mkdir -p /opt/docker/portainer-agent
```
```sh
cd /opt/docker/portainer-agent
```
```sh
sudo touch .env
```
```sh
sudo chmod 600 .env
```
```sh
sudo nano .env
```

Set the following values. Replace the placeholder with the central server's actual secret.

```dotenv
PORTAINER_VERSION=2.39.0
BIND_IP=192.168.1.4
AGENT_SECRET=REPLACE_WITH_SERVER_SECRET
```

Create `compose.yaml`:

```yaml
services:
  portainer-agent:
    image: portainer/agent:${PORTAINER_VERSION}
    container_name: portainer_agent
    restart: always
    ports:
      - "${BIND_IP}:9001:9001"
    environment:
      AGENT_SECRET: ${AGENT_SECRET:?required}
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /var/lib/docker/volumes:/var/lib/docker/volumes
    security_opt:
      - no-new-privileges:true
    logging:
      driver: local
      options:
        max-size: "20m"
        max-file: "5"
```

The volume path assumes the default Docker data directory. Adjust the source path if required.

## 4. Firewall

Apply network firewall rules before publishing the agent port:

| Source | Destination | TCP port |
|---|---|---|
| Authorized admin network | 192.168.1.10 | 9443 |
| 192.168.1.10 | 192.168.1.4 | 9001 |

Deny other sources to these ports. For Docker's iptables backend, the following example restricts the agent's published port on `192.168.1.4`:

```bash
sudo iptables -I DOCKER-USER 1 -p tcp ! -s 192.168.1.10 -m conntrack --ctdir ORIGINAL --ctorigdst 192.168.1.4 --ctorigdstport 9001 -j DROP
```

Persist the rule using the host's firewall management system. Use equivalent rules for nftables. UFW alone may not filter Docker-published ports.

## 5. Start and Register Agent

On `192.168.1.4`:

```sh
cd /opt/docker/portainer-agent
```
```sh
sudo docker compose config --quiet
```
```sh
sudo docker compose pull
```
```sh
sudo docker compose up -d
```
```sh
sudo docker compose ps
```
```sh
sudo docker logs --tail=50 portainer_agent
```

On `192.168.1.10`:

```sh
curl -k --connect-timeout 5 https://192.168.1.4:9001/ping
```

In Portainer, navigate to **Environments > Add environment > Docker Standalone > Agent**.

- Name: `docker-host-04`
- Environment address: `192.168.1.4:9001`
- Click **Connect**.

Open the environment and select **Containers**. Repeat for additional hosts with their own IP addresses.

## 6. Operations

- Verify environments are online and container lists are visible.
- Restrict administrator access; Docker socket access is effectively root-level access.
- Never expose agent ports or Docker sockets to the public internet.
- Keep `.env` files private and out of Git. Rotate shared secrets on the server and all agents together if exposed.
- Back up Portainer via **Settings > Back up Portainer**. Store encrypted backups off-host and test restoration.
- Back up application data separately; Portainer backups do not replace workload backups.
- Before upgrades, back up Portainer, check release notes, and update server and agents to matching supported versions. Do not downgrade against migrated data; restore the compatible backup if rollback is required.
- Portainer provides container management and live statistics, not full historical monitoring or alerting.

