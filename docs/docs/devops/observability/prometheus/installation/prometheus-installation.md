# Prometheus — Native Linux Installation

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
systemctl cat prometheus.service
sudo ss -lntp 'sport = :9090'
```

A missing unit is expected. Stop if the unit, listener, configuration, binaries or data from a previous installation exist. Confirm adequate capacity and record existing firewall rules before changing them.

## Prerequisites

Ubuntu Linux (amd64), systemd, sudo, curl, tar, jq, and CA certificates. Run commands in Bash. Use a trusted network or configure an approved proxy if required.

Before proceeding, verify `/opt` is a dedicated mounted filesystem and is configured to mount at boot. Size storage for retention, WAL and compaction overhead; 25 GB is not a disk quota.

```bash
findmnt --mountpoint /opt || exit 1
df -h /opt
command -v prometheus || true
command -v promtool || true
sudo ls -ld /etc/prometheus /opt/prometheus
```

Missing paths are expected.

## Download and verify

``` bash
sudo apt install -y curl tar jq ca-certificates
VERSION=3.16.0
PKG="prometheus-${VERSION}.linux-amd64"
URL="https://github.com/prometheus/prometheus/releases/download/v${VERSION}"
WORK=$(mktemp -d) || exit 1
cd "$WORK" || exit 1
curl -fLO "$URL/$PKG.tar.gz" || exit 1
curl -fLO "$URL/sha256sums.txt" || exit 1
grep -F " $PKG.tar.gz" sha256sums.txt | sha256sum -c - || { echo "Checksum failed" >&2; exit 1; }
tar -xzf "$PKG.tar.gz" || exit 1
sudo install -o root -g root -m 0755 "$PKG/prometheus" "$PKG/promtool" /usr/local/bin/
```

## User and directories

``` bash
getent passwd prometheus || sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin prometheus
sudo install -d -o root -g prometheus -m 0750 /etc/prometheus /etc/prometheus/rules /opt/prometheus
sudo install -d -o prometheus -g prometheus -m 0750 /opt/prometheus/data
```

## Configuration

Write the YAML below using `sudoedit /etc/prometheus/prometheus.yml`. Adjust labels and retention to match the host and available storage.

``` yaml
global:
  scrape_interval: 15s
  scrape_timeout: 10s
  evaluation_interval: 15s
  external_labels:
    environment: production
    cluster: monitoring-01
storage:
  tsdb:
    retention:
      time: 30d
      size: 25GB
rule_files:
  - "/etc/prometheus/rules/*.yml"
scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ["127.0.0.1:9090"]
        labels:
          hostname: monitoring
          environment: production
```

``` bash
sudo chown root:prometheus /etc/prometheus/prometheus.yml
sudo chmod 0640 /etc/prometheus/prometheus.yml
sudo -u prometheus /usr/local/bin/promtool check config /etc/prometheus/prometheus.yml || exit 1
```

## Systemd service

Write the following unit using `sudoedit /etc/systemd/system/prometheus.service`. The mount assertion assumes `/opt` is a dedicated mount; remove that assertion only if the intended storage layout differs.

``` ini
[Unit]
Description=Prometheus Monitoring Server
Wants=network-online.target
After=network-online.target
RequiresMountsFor=/opt/prometheus/data
AssertPathIsMountPoint=/opt
[Service]
Type=simple
User=prometheus
Group=prometheus
WorkingDirectory=/opt/prometheus
ExecStartPre=/usr/local/bin/promtool check config /etc/prometheus/prometheus.yml
ExecStart=/usr/local/bin/prometheus --config.file=/etc/prometheus/prometheus.yml --storage.tsdb.path=/opt/prometheus/data --web.listen-address=127.0.0.1:9090 --log.level=info --log.format=logfmt
ExecReload=/usr/local/bin/promtool check config /etc/prometheus/prometheus.yml
ExecReload=/bin/kill -HUP $MAINPID
Restart=on-failure
RestartSec=5s
TimeoutStopSec=120s
LimitNOFILE=65536
UMask=0027
NoNewPrivileges=true
PrivateTmp=true
PrivateDevices=true
ProtectSystem=strict
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectKernelLogs=true
ProtectControlGroups=true
RestrictSUIDSGID=true
RestrictRealtime=true
LockPersonality=true
CapabilityBoundingSet=
AmbientCapabilities=
ReadWritePaths=/opt/prometheus/data
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
```

## Start and verify

``` bash
sudo systemd-analyze verify /etc/systemd/system/prometheus.service || exit 1
sudo systemctl daemon-reload
sudo systemctl enable --now prometheus || exit 1
sudo systemctl status prometheus --no-pager
systemctl is-enabled prometheus
systemctl is-active prometheus
curl --noproxy '*' -fsS --retry 30 --retry-connrefused --retry-delay 2 http://127.0.0.1:9090/-/ready
curl --noproxy '*' -fsS http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job:.labels.job,health,lastError}'
```

Keep port 9090 private. Allow disk headroom beyond the retention limit. Back up configuration and rules; plan TSDB backups separately.

## Cleanup

```bash
# Remove only the download workspace created above.
cd /
[ -n "${WORK:-}" ] && rm -rf -- "$WORK"
```

## Acceptance

```bash
# Require a healthy self-scrape after the first scrape interval.
curl --noproxy '*' -fsS http://127.0.0.1:9090/api/v1/targets | jq -e '.data.activeTargets | any(.labels.job == "prometheus" and .health == "up")'
sudo ss -lntp 'sport = :9090'
```

Expect true and loopback only. Retry after one scrape interval if needed.

## Rollback and backup

On failed fresh installation, stop and disable the new service. Preserve logs, configuration and TSDB for investigation; do not delete data.

```bash
sudo systemctl disable --now prometheus
sudo journalctl -u prometheus -n 100 --no-pager
```

For a consistent backup, stop Prometheus in an approved window, copy `/etc/prometheus`, `/opt/prometheus/data`, the unit and both binaries to approved backup storage, then start and verify readiness. Restore only with the service stopped, matching binary version and original ownership. Validate with promtool before starting.

## Troubleshooting and handover

```bash
# Inspect service failures and effective unit.
sudo journalctl -u prometheus -b -n 100 --no-pager
systemctl cat prometheus
sudo ss -lntp 'sport = :9090'
```

Check configuration syntax, permissions, port conflicts and disk capacity before retrying. Record installed version, validation output, backup location and change result. Verify service recovery after an approved reboot. Review security advisories and test upgrades separately.
