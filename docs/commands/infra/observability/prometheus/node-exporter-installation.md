# Node Exporter — Native Linux Installation

Scope: Ubuntu amd64, systemd, single-host monitoring stack. Fresh installation only.

Release status: review candidate; validate approved versions and execute in staging before production. Existing installations require a separate change plan.

## 0. Preflight

Run in Bash. Stop on any unexpected error. Obtain change approval and record the host, operator, approved versions and maintenance window. Use an approved repository/network. Do not run over an existing installation.

```bash
# Check OS, architecture, resources and privileges.
cat /etc/os-release
uname -m
free -h
df -h / /opt /var
df -i / /opt /var
sudo -v
# Inspect existing service and listener; expect no installation or listener.
systemctl cat node_exporter.service
sudo ss -lntp 'sport = :9100'
```

A missing unit is expected. Stop if the unit, listener, configuration, binaries or data from a previous installation exist. Confirm adequate capacity and record existing firewall rules before changing them.

## Prerequisites

Ubuntu Linux (amd64), systemd, sudo, curl, tar, jq, and CA certificates. Run commands in Bash. Use a trusted network or configure an approved proxy if required.

Prometheus must already be healthy on this host. Install dependencies and inspect existing files.

```bash
sudo apt update
sudo apt install -y curl tar jq ca-certificates
command -v node_exporter || true
curl --noproxy '*' -fsS http://127.0.0.1:9090/-/ready || exit 1
```

## Download and verify

``` bash
VERSION=1.13.1
PKG="node_exporter-${VERSION}.linux-amd64"
URL="https://github.com/prometheus/node_exporter/releases/download/v${VERSION}"
WORK=$(mktemp -d) || exit 1
cd "$WORK" || exit 1
curl -fLO "$URL/$PKG.tar.gz" || exit 1
curl -fLO "$URL/sha256sums.txt" || exit 1
grep -F " $PKG.tar.gz" sha256sums.txt | sha256sum -c - || { echo "Checksum failed" >&2; exit 1; }
tar -xzf "$PKG.tar.gz" || exit 1
sudo install -o root -g root -m 0755 "$PKG/node_exporter" /usr/local/bin/
node_exporter --version
getent passwd node_exporter || sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin node_exporter
```

## Systemd service

Write the following unit using `sudoedit /etc/systemd/system/node_exporter.service`.

``` ini
[Unit]
Description=Prometheus Node Exporter
Wants=network-online.target
After=network-online.target
[Service]
Type=simple
User=node_exporter
Group=node_exporter
ExecStart=/usr/local/bin/node_exporter --web.listen-address=127.0.0.1:9100 --log.level=info
Restart=on-failure
RestartSec=5s
TimeoutStopSec=30s
UMask=0027
NoNewPrivileges=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectKernelLogs=true
ProtectControlGroups=true
RestrictSUIDSGID=true
RestrictRealtime=true
LockPersonality=true
CapabilityBoundingSet=
AmbientCapabilities=
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
```

Avoid mount and device isolation that changes host metric visibility.

## Start and verify

``` bash
sudo systemd-analyze verify /etc/systemd/system/node_exporter.service || exit 1
sudo systemctl daemon-reload
sudo systemctl enable --now node_exporter || exit 1
sudo systemctl status node_exporter --no-pager
systemctl is-enabled node_exporter
systemctl is-active node_exporter
curl --noproxy '*' -fsS http://127.0.0.1:9100/metrics -o /tmp/node_exporter_metrics.txt
grep '^node_filesystem_size_bytes{' /tmp/node_exporter_metrics.txt
grep '^node_scrape_collector_success{' /tmp/node_exporter_metrics.txt | grep ' 0$' || true
```

Review unsuccessful collectors; unsupported hardware or kernel features can produce zero. Keep port 9100 private for local scraping.

## Prometheus integration

``` bash
BACKUP="/etc/prometheus/prometheus.yml.bak.$(date +%Y%m%d-%H%M%S)"
sudo cp -a /etc/prometheus/prometheus.yml "$BACKUP" || exit 1
printf 'Backup: %s\n' "$BACKUP"
sudoedit /etc/prometheus/prometheus.yml
```

Append the following job under the existing `scrape_configs` list. Adjust host labels.

``` yaml
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]
        labels:
          hostname: monitoring
          environment: production
```

``` bash
sudo -u prometheus /usr/local/bin/promtool check config /etc/prometheus/prometheus.yml || exit 1
# Reload only after successful validation.
sudo systemctl reload prometheus
# Wait for a scrape; repeat the checks until healthy (maximum 120s).
curl --noproxy '*' -fsS http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job:.labels.job,health,lastError}'
curl --noproxy '*' -fsSG http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=node_memory_MemTotal_bytes' | jq '.data.result'
```

Expected: both targets UP and a non-empty query result.

## Cleanup

```bash
# Remove only the download workspace created above.
cd /
[ -n "${WORK:-}" ] && rm -rf -- "$WORK"
```

## Acceptance

```bash
curl --noproxy '*' -fsS http://127.0.0.1:9090/api/v1/targets | jq -e '.data.activeTargets | (length == 2 and all(.health == "up"))'
sudo ss -lntp 'sport = :9100'
```

Expect true, a non-empty memory query and loopback only. Investigate failed required collectors.

## Rollback and backup

Restore the exact backup recorded during integration before disabling the exporter. If the shell was closed, set BACKUP to the recorded path.

```bash
sudo cp -a "${BACKUP:?Set recorded backup path}" /etc/prometheus/prometheus.yml || exit 1
sudo -u prometheus /usr/local/bin/promtool check config /etc/prometheus/prometheus.yml || exit 1
sudo systemctl reload prometheus || exit 1
sudo systemctl disable --now node_exporter
```

Verify Prometheus self-scrape remains UP. Back up the exporter binary, unit and Prometheus configuration to approved storage. Restore matching versions and permissions, reload systemd and repeat acceptance checks.

## Troubleshooting and handover

```bash
# Inspect service failures and effective unit.
sudo journalctl -u node_exporter -b -n 100 --no-pager
systemctl cat node_exporter
sudo ss -lntp 'sport = :9100'
```

Check configuration syntax, permissions, port conflicts and disk capacity before retrying. Record installed version, validation output, backup location and change result. Verify service recovery after an approved reboot. Review security advisories and test upgrades separately.
