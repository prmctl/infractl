# Node Exporter — Production Installation Runbook

Install Node Exporter on Ubuntu/Debian using the distribution-maintained package. Prometheus runs on a separate server and scrapes metrics over TCP port 9100.

Example addresses (replace with actual addresses):

- Prometheus server: `192.168.1.10`
- Monitored server: `192.168.1.12`

Use a trusted private monitoring network. For untrusted networks, use TLS with authentication or a secure VPN. Do not expose port 9100 to the public internet.

## 1. Configure firewall

Before installing Node Exporter, restrict inbound TCP port 9100 to the Prometheus server's actual source IP.

If UFW is installed, check its status and existing rules:

```bash
sudo ufw status numbered
```

If UFW is active and equivalent rules are not already present, run:

```bash
sudo ufw insert 1 allow in proto tcp from 192.168.1.10 to any port 9100
sudo ufw insert 2 deny in proto tcp from any to any port 9100
sudo ufw status numbered
```

Verify the allow rule precedes the deny rule and that IPv6 access is also restricted if available. On subsequent runs, inspect existing rules instead of blindly inserting them again.

If UFW is inactive or unavailable, apply equivalent restrictions using the existing host or network firewall before proceeding. Do not enable UFW blindly on a remote server.

## 2. Install and start

Run on each monitored server:

```bash
sudo apt-get update && \
  sudo apt-get install -y prometheus-node-exporter && \
  sudo systemctl enable --now prometheus-node-exporter
```

## 3. Verify installation

```bash
systemctl is-active prometheus-node-exporter
systemctl is-enabled prometheus-node-exporter
systemctl show prometheus-node-exporter -p User -p Group
sudo ss -lntp 'sport = :9100'
dpkg-query -W prometheus-node-exporter
curl --noproxy '*' --connect-timeout 5 --max-time 15 \
  -fsS -o /dev/null -w 'HTTP %{http_code}\n' \
  http://127.0.0.1:9100/metrics
```

Expected: active, enabled, a non-root service user, a network-accessible listener on port 9100, and HTTP 200. If configured to bind only to a private IP, use that IP instead of loopback for the HTTP test.

For troubleshooting:

```bash
sudo journalctl -u prometheus-node-exporter -n 50 --no-pager
```

## 4. Configure remote Prometheus

On the Prometheus server, verify connectivity to the monitored server:

```bash
curl --noproxy '*' --connect-timeout 5 --max-time 15 \
  -fsS -o /dev/null -w 'HTTP %{http_code}\n' \
  http://192.168.1.12:9100/metrics
```

Expected: HTTP 200. Also verify from an unauthorized host that port 9100 is inaccessible.

Add the target under `scrape_configs` in `prometheus.yml`. If the `node` job already exists, append the target to its existing configuration rather than creating a duplicate job.

```yaml
scrape_configs:
  - job_name: node
    static_configs:
      - targets:
          - '192.168.1.12:9100'
```

For a native systemd Prometheus installation with the standard configuration path, validate and reload:

```bash
promtool check config /etc/prometheus/prometheus.yml && \
  sudo systemctl reload prometheus
```

If reload is unsupported or Prometheus uses a different deployment method, use its normal configuration reload procedure after validation.

## 5. Confirm monitoring

Open the Prometheus Targets page and confirm the new target is UP, or run this PromQL query:

```promql
up{job="node", instance="192.168.1.12:9100"}
```

Expected value: `1` (assuming the default instance label is unchanged).

## Maintenance

Manage Node Exporter updates through the operating system's approved patch management process. After updates, verify service health and target availability again.
