# OpenVPN — Production Monitoring Runbook

Monitor OpenVPN Community Edition on Ubuntu/Debian using a native systemd service and a remote Prometheus server. This runbook uses [natrontech/openvpn-exporter](https://github.com/natrontech/openvpn-exporter) on TCP 9176. Node Exporter remains responsible for host metrics.

Example addresses: Prometheus `192.168.1.10`, OpenVPN host `192.168.1.12`. Replace these with actual private addresses. Use a trusted monitoring network or encrypted transport; never expose the metrics endpoint publicly.

## 1. Identify the OpenVPN status file

```bash
systemctl list-units 'openvpn*' --all
sudo grep -REn '^[[:space:]]*(status|status-version)[[:space:]]' /etc/openvpn/
sudo find /run/openvpn* /var/log/openvpn* -type f -iname '*status*' 2>/dev/null
```

Reuse an existing, regularly updated compatible status file. If none exists, configure the active OpenVPN server instance with:

```conf
status /var/log/openvpn/status.log 10
status-version 3
```

Ensure the parent directory exists and the OpenVPN service can write the file. Apply changes only during an approved maintenance window: restarting OpenVPN can disconnect clients. Do not restart an already correctly configured VPN.

## 2. Configure firewall before starting the exporter

```bash
sudo ufw status numbered
```

If UFW is active, inspect existing rules and add the following only if equivalent correctly ordered rules are absent:

```bash
sudo ufw insert 1 allow in proto tcp from 192.168.1.10 to any port 9176
sudo ufw insert 2 deny in proto tcp from any to any port 9176
```

Otherwise enforce the same restriction using the existing host or network firewall. Verify IPv6 restrictions where applicable. Do not enable UFW blindly on a remote server or modify existing VPN/SSH access rules.

## 3. Install OpenVPN Exporter

```bash
sudo apt-get update
sudo apt-get install -y curl ca-certificates acl
uname -m
```

Download an approved, pinned Linux release matching the CPU architecture from the [release page](https://github.com/natrontech/openvpn-exporter/releases), together with `checksums.txt`. Do not automatically install the latest release on production hosts.

In the download directory, set `ARCHIVE` to the exact downloaded archive name and run:

```bash
ARCHIVE='REPLACE_WITH_DOWNLOADED_ARCHIVE.tar.gz'
( set -eu
  sha256sum --ignore-missing --check checksums.txt
  grep -F " $ARCHIVE" checksums.txt >/dev/null
  WORKDIR=$(mktemp -d)
  trap 'rm -rf "$WORKDIR"' EXIT
  tar -xzf "$ARCHIVE" -C "$WORKDIR"
  BIN=$(find "$WORKDIR" -type f -name openvpn-exporter -print -quit)
  test -n "$BIN"
  sudo install -o root -g root -m 0755 "$BIN" /usr/local/bin/openvpn-exporter
)
```

Stop if verification fails. For artifact authenticity, verify signed checksums or provenance using the upstream [security instructions](https://github.com/natrontech/openvpn-exporter/blob/main/SECURITY.md) before installation. Record the approved release version.

## 4. Configure least-privilege access and systemd

```bash
id openvpn-exporter >/dev/null 2>&1 || sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin openvpn-exporter
```

Replace the status path below with the actual path. Grant read access only to the status file and traversal access to its parent directories where needed. Never grant access to private keys or credentials.

```bash
STATUS_FILE=/var/log/openvpn/status.log
sudo setfacl -m u:openvpn-exporter:r-- "$STATUS_FILE"
sudo -u openvpn-exporter test -r "$STATUS_FILE"
```

If the test fails, inspect parent permissions with `namei -l "$STATUS_FILE"` and grant narrowly scoped traversal access. Ensure permissions survive file recreation, VPN restart and reboot (especially for files under `/run`); configure persistent access using the existing service's file creation policy or a dedicated status directory. A one-time file ACL alone is not sufficient if the file is recreated.

Create `/etc/systemd/system/openvpn-exporter.service`:

```ini
[Unit]
Description=OpenVPN Prometheus Exporter
Wants=network-online.target
After=network-online.target

[Service]
User=openvpn-exporter
Group=openvpn-exporter
Environment=OPENVPN_STATUS_FILES=/var/log/openvpn/status.log
Environment=OPENVPN_LISTEN_ADDRESS=192.168.1.12:9176
Environment=OPENVPN_IGNORE_INDIVIDUALS=true
ExecStart=/usr/local/bin/openvpn-exporter
Restart=on-failure
RestartSec=5s
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
```

Adjust the private listen address and status path. Multiple status files can be specified as a comma-separated list. The privacy option suppresses several client labels, but common names may still be exposed; treat metrics as sensitive.

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now openvpn-exporter
```

## 5. Verify installation

```bash
systemctl status openvpn-exporter --no-pager
sudo ss -lntp 'sport = :9176'
curl --noproxy '*' --connect-timeout 5 --max-time 15 -fsS http://192.168.1.12:9176/metrics | grep -E '^openvpn_(up|status_update_time_seconds|server_connected_clients)(\{| )'
```

Confirm `openvpn_up` equals 1 for every configured status file and timestamps advance. Repeat permission checks after the next planned VPN restart or reboot.

## 6. Configure remote Prometheus

From the Prometheus server:

```bash
curl --noproxy '*' --connect-timeout 5 --max-time 15 -fsS -o /dev/null http://192.168.1.12:9176/metrics
```

Add to the existing `scrape_configs` list (reuse an existing `openvpn` job if present):

```yaml
scrape_configs:
  - job_name: openvpn
    scrape_interval: 30s
    scrape_timeout: 10s
    static_configs:
      - targets: ['192.168.1.12:9176']
```

```bash
promtool check config /etc/prometheus/prometheus.yml && sudo systemctl reload prometheus
```

Use the deployment's normal reload procedure if systemd reload is unsupported. Confirm the target is UP.

## 7. Grafana and alerts

| PromQL | Purpose |
|---|---|
| `up{job="openvpn"}` | Exporter reachability |
| `openvpn_up{job="openvpn"}` | Status parsing health |
| `openvpn_server_connected_clients{job="openvpn"}` | Active connections |
| `time() - openvpn_status_update_time_seconds{job="openvpn"}` | Status age in seconds |

Example Prometheus rule file (load it through `rule_files`):

```yaml
groups:
  - name: openvpn
    rules:
      - alert: OpenVPNExporterDown
        expr: up{job="openvpn"} == 0
        for: 2m
        labels:
          severity: critical
      - alert: OpenVPNStatusUnavailable
        expr: (openvpn_up{job="openvpn"} == 0) or (up{job="openvpn"} == 1 unless on(job, instance) openvpn_up{job="openvpn"})
        for: 2m
        labels:
          severity: critical
      - alert: OpenVPNStatusStale
        expr: time() - openvpn_status_update_time_seconds{job="openvpn"} > 120
        for: 2m
        labels:
          severity: critical
```

Adjust freshness threshold to the actual status update interval. Validate rules with `promtool check rules` and configuration with `promtool check config` before reload. Configure Alertmanager separately. Zero connected clients is not necessarily a failure. Status monitoring does not prove tunnel connectivity; use a synthetic VPN client and an internal reachability probe for end-to-end checks.

## 8. Troubleshooting and maintenance

```bash
sudo journalctl -u openvpn-exporter -n 100 --no-pager
sudo systemctl cat openvpn-exporter
```

Check status file freshness, format, permissions, firewall and private IP binding. Upgrade only to approved verified releases; retain the previous binary for rollback. Restarting the exporter alone does not require restarting OpenVPN.

## References

- https://github.com/natrontech/openvpn-exporter
- https://github.com/natrontech/openvpn-exporter/releases
- https://github.com/natrontech/openvpn-exporter/blob/main/SECURITY.md

Scope: native OpenVPN Community Edition, not Access Server or Docker. Commands require environment-specific validation; this runbook has not been executed on the target infrastructure.
