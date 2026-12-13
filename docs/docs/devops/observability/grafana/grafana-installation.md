# Grafana OSS --- Native Linux Installation

Scope: Ubuntu amd64, systemd, single-host monitoring stack. Fresh installation only.

Revision 6 — TLS preflight, readiness and failure handling.

Release status: review candidate; validate approved versions and execute in staging before production. Existing installations require a separate change plan.

## 0. Preflight

Run in Bash. Execute each block in order; stop on any unexpected error. Enable pipeline failure propagation with `set -o pipefail` in the same shell before running commands. Expected missing-unit/package checks are exceptions. Obtain change approval and record the host, operator, approved versions and maintenance window. Use an approved repository/network. Do not run over an existing installation.

```bash
# Check OS, architecture, resources and privileges.
cat /etc/os-release
uname -m
free -h
df -h / /opt /var
df -i / /opt /var
sudo -v
# Inspect existing service and listener; expect no installation or listener.
systemctl cat grafana-server.service
sudo ss -lntp 'sport = :3000'
```

A missing unit is expected. Stop if the unit, listener, configuration, binaries or data from a previous installation exist. Confirm adequate capacity and record existing firewall rules before changing them.

Verify Prometheus and Node Exporter are healthy before installing Grafana. Inspect existing package and data paths.

```bash
dpkg -l grafana grafana-enterprise
sudo ls -ld /etc/grafana /var/lib/grafana
curl --noproxy '*' -fsS http://127.0.0.1:9090/-/ready || exit 1
```

Missing packages and paths are expected.

## 1. Repository and package

``` bash
sudo apt update
sudo apt install -y curl ca-certificates gnupg jq openssl
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://apt.grafana.com/gpg.key -o /tmp/grafana.gpg.key
gpg --show-keys --with-fingerprint /tmp/grafana.gpg.key
# Verify fingerprint against https://apt.grafana.com/ before proceeding.
sudo gpg --dearmor --output /etc/apt/keyrings/grafana.gpg /tmp/grafana.gpg.key
sudo chmod 0644 /etc/apt/keyrings/grafana.gpg
echo 'deb [arch=amd64 signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main' | sudo tee /etc/apt/sources.list.d/grafana.list
sudo apt update
apt-cache madison grafana
sudo apt-get -s install grafana=13.3.2
sudo apt install -y grafana=13.3.2 || exit 1
grafana --version
```

Review the simulation before installation. Use a supported patched version if the pinned version is unavailable or outdated. Use an approved proxy if required.

## 2. Configuration

Start with loopback access until the admin password is changed.

``` bash
sudo cp -a /etc/grafana/grafana.ini "/etc/grafana/grafana.ini.bak.$(date +%Y%m%d-%H%M%S)"
sudo tee /etc/grafana/grafana.ini >/dev/null <<'INI'
[paths]
data = /var/lib/grafana
logs = /var/log/grafana
plugins = /var/lib/grafana/plugins
provisioning = /etc/grafana/provisioning

[server]
protocol = http
http_addr = 127.0.0.1
http_port = 3000
domain = localhost
root_url = http://localhost:3000/
serve_from_sub_path = false
enable_gzip = true

[database]
type = sqlite3
path = grafana.db
wal = true

[security]
admin_user = admin
cookie_secure = false
cookie_samesite = lax
allow_embedding = false
disable_brute_force_login_protection = false

[users]
allow_sign_up = false
allow_org_create = false
auto_assign_org_role = Viewer

[auth.anonymous]
enabled = false

[auth.basic]
enabled = true

[analytics]
reporting_enabled = false
check_for_updates = false
check_for_plugin_updates = false

[plugins]
preinstall_disabled = true

[log]
mode = console
level = info

[metrics]
enabled = true

[dashboards]
min_refresh_interval = 10s

[unified_alerting]
enabled = true

[smtp]
enabled = false
INI
sudo chown root:grafana /etc/grafana/grafana.ini
sudo chmod 0640 /etc/grafana/grafana.ini
```

The example disables automatic plugin preinstallation for restricted networks. Verify `preinstall_disabled` against the installed version’s defaults (`/usr/share/grafana/conf/defaults.ini`); if required plugins are missing, install approved compatible versions through the approved repository or offline process. Do not disable signature verification.

## 3. Provision Prometheus

``` bash
sudo install -d -o root -g grafana -m 0750 /etc/grafana/provisioning/datasources
sudo tee /etc/grafana/provisioning/datasources/prometheus.yml >/dev/null <<'YAML'
apiVersion: 1
datasources:
  - name: Prometheus
    uid: prometheus
    type: prometheus
    access: proxy
    orgId: 1
    url: http://127.0.0.1:9090
    isDefault: true
    editable: false
    version: 1
    jsonData:
      httpMethod: POST
      timeInterval: 15s
      prometheusType: Prometheus
YAML
sudo chown root:grafana /etc/grafana/provisioning/datasources/prometheus.yml
sudo chmod 0640 /etc/grafana/provisioning/datasources/prometheus.yml
sudo systemctl enable --now grafana-server || exit 1
set -o pipefail
curl --noproxy '*' -fsS --retry 30 --retry-connrefused --retry-delay 2 --retry-max-time 120 --connect-timeout 3 --max-time 10 http://127.0.0.1:3000/api/health | jq -e '.database == "ok"' || exit 1
sudo ss -lntp 'sport = :3000'
systemctl is-active grafana-server || exit 1
```

## 4. Admin password and datasource test

``` bash
sudo -v
read -r -s -p 'New Grafana admin password: ' GRAFANA_PASSWORD
echo
sudo -u grafana grafana cli --homepath /usr/share/grafana --config /etc/grafana/grafana.ini admin reset-admin-password "$GRAFANA_PASSWORD" || { unset GRAFANA_PASSWORD; exit 1; }
unset GRAFANA_PASSWORD
curl --noproxy '*' -fsS -u admin http://127.0.0.1:3000/api/datasources/uid/prometheus/health | jq -e '.status == "OK"' || exit 1
```

Use a strong unique password. The CLI password may briefly appear in process arguments. Confirm success before continuing.

## 5. Production HTTPS access

Example: 192.168.1.10/24. Adjust IP and allowed subnet for each host. Before changing the bind address, restrict TCP 3000 to approved LAN/VPN sources using the existing host or network firewall. Do not blindly enable UFW on a remote server; preserve SSH and existing services. Do not configure public port forwarding.

``` bash
# Check address and firewall
ip -br -4 addr
sudo ufw status verbose
# Example rules for an already active UFW; review existing rules first.
# sudo ufw allow from 192.168.1.0/24 to 192.168.1.10 port 3000 proto tcp
# sudo ufw deny 3000/tcp
```

Ensure the specific allow precedes the deny and no earlier broad allow overrides it. Verify VPN source addresses and test from allowed and disallowed networks.

### 5.1 Certificate preparation — choose one path

Production: obtain an approved internal CA-signed certificate with IP SAN `192.168.1.10` (adjust for the actual host), matching unencrypted service key, any required intermediate certificates in the server certificate chain, and the trusted CA certificate. Verify their provenance. The example assumes files in the current directory. Never expose the HTTP listener to the LAN. Do not overwrite existing TLS files; renewals require a separate change plan.

```bash
sudo install -d -o root -g grafana -m 0750 /etc/grafana/tls || exit 1
sudo test ! -e /etc/grafana/tls/server.crt && sudo test ! -e /etc/grafana/tls/server.key || exit 1
```

**Production (CA-signed):**

```bash
test -s server.crt && test -s server.key && test -s internal-ca.crt || exit 1
sudo install -o root -g grafana -m 0640 server.crt /etc/grafana/tls/server.crt || exit 1
sudo install -o root -g grafana -m 0640 server.key /etc/grafana/tls/server.key || exit 1
sudo install -o root -g grafana -m 0640 internal-ca.crt /etc/grafana/tls/trust.crt || exit 1
```

**Lab only (self-signed alternative):** use only if explicitly approved; do not run after the production block. Distribute only the public certificate securely and verify its fingerprint independently. Never distribute the private key.

```bash
sudo test ! -e /etc/grafana/tls/server.crt && sudo test ! -e /etc/grafana/tls/server.key || exit 1
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/grafana/tls/server.key \
  -out /etc/grafana/tls/server.crt \
  -subj '/CN=192.168.1.10' \
  -addext 'subjectAltName=IP:192.168.1.10' || exit 1
sudo chown root:grafana /etc/grafana/tls/server.{crt,key} || exit 1
sudo chmod 0640 /etc/grafana/tls/server.{crt,key} || exit 1
sudo install -o root -g grafana -m 0640 /etc/grafana/tls/server.crt /etc/grafana/tls/trust.crt || exit 1
```

### 5.2 Mandatory TLS preflight

Do not change the listener until every check succeeds. Confirm the intended IP is assigned locally and firewall rules are in place.

```bash
set -o pipefail
for f in server.crt server.key trust.crt; do
  sudo test -s "/etc/grafana/tls/$f" || exit 1
  sudo -u grafana test -r "/etc/grafana/tls/$f" || exit 1
done
sudo openssl x509 -in /etc/grafana/tls/server.crt -noout -subject -issuer -dates -ext subjectAltName || exit 1
sudo openssl x509 -in /etc/grafana/tls/server.crt -noout -checkend 0 || exit 1
sudo openssl x509 -in /etc/grafana/tls/server.crt -noout -checkip 192.168.1.10 || exit 1
cert_pub=$(sudo openssl x509 -in /etc/grafana/tls/server.crt -pubkey -noout) || exit 1
key_pub=$(sudo openssl pkey -in /etc/grafana/tls/server.key -passin pass: -pubout) || exit 1
[[ -n "$cert_pub" && "$cert_pub" == "$key_pub" ]] || exit 1
unset cert_pub key_pub
sudo openssl verify -purpose sslserver -verify_ip 192.168.1.10 \
  -CAfile /etc/grafana/tls/trust.crt \
  -untrusted /etc/grafana/tls/server.crt /etc/grafana/tls/server.crt || exit 1
```

### 5.3 Activate HTTPS

```bash
sudo cp -a /etc/grafana/grafana.ini /etc/grafana/grafana.ini.pre-https || exit 1
sudoedit /etc/grafana/grafana.ini
```

Replace only the existing keys in their respective sections; do not duplicate sections or replace the entire file. Preserve all other configuration, including security, database and provisioning settings.

```ini
[server]
protocol = https
http_addr = 192.168.1.10
http_port = 3000
domain = 192.168.1.10
root_url = https://192.168.1.10:3000/
cert_file = /etc/grafana/tls/server.crt
cert_key = /etc/grafana/tls/server.key

[security]
cookie_secure = true
```

```bash
sudo systemctl restart grafana-server || exit 1
set -o pipefail
sudo curl --noproxy '*' --cacert /etc/grafana/tls/trust.crt -fsS \
  --retry 30 --retry-connrefused --retry-delay 2 --retry-max-time 120 \
  --connect-timeout 3 --max-time 10 https://192.168.1.10:3000/api/health \
  | jq -e '.database == "ok"' || exit 1
sudo ss -lntp 'sport = :3000'
systemctl is-active grafana-server
```

Expect true and a listener owned by Grafana on the intended IP only. `active (running)` alone does not establish readiness; startup may take tens of seconds. Check `NRestarts` and `MainPID` twice over 30 seconds; the counter must not increase and PID must remain stable. Test from an approved client with the CA installed, and confirm denied clients cannot connect. Never bypass TLS verification.

If HTTPS activation fails, stop Grafana and investigate. To return to the verified loopback-only HTTP configuration, restore `/etc/grafana/grafana.ini.pre-https` with `sudo cp -a`, then restart and repeat the loopback health check. Keep LAN restrictions in place. Never fall back to LAN HTTP.

## 6. Operations

``` bash
sudo journalctl -u grafana-server -n 100 --no-pager
sudo systemctl is-enabled grafana-server
```

In Explore, query `up`; expect both local targets to return 1. Back up configuration, provisioning, plugins and the SQLite database using a consistent SQLite backup or a stopped service. Monitor certificate expiry and schedule renewal before expiration. Review security updates regularly; automatic update checks are disabled in this configuration. SMTP and alert delivery require separate configuration.

## Acceptance and rollback

Confirm HTTPS login, healthy datasource, `up` returning two healthy targets, and a working node metric query. Verify the service is enabled and no HTTP listener is exposed.

On failure, disable the new service and revert only firewall changes introduced by this change. Preserve configuration and database; do not purge the package.

```bash
sudo systemctl disable --now grafana-server
sudo journalctl -u grafana-server -n 100 --no-pager
```

For backup, stop Grafana in an approved window and copy `/etc/grafana`, `/var/lib/grafana` and any systemd overrides to encrypted approved storage. Start and verify afterward. Restore with Grafana stopped, matching package version, original ownership and permissions, then repeat HTTPS and datasource checks. Protect TLS keys and database secrets.

## Troubleshooting and handover

```bash
# Inspect service failures and effective unit.
sudo journalctl -u grafana-server -b -n 100 --no-pager
systemctl cat grafana-server
sudo ss -lntp 'sport = :3000'
```

```bash
sudo systemctl show grafana-server -p NRestarts -p MainPID -p ActiveState -p SubState -p ExecMainStatus -p Result
sudo journalctl -u grafana-server -b --no-pager -l | tail -100
sudo namei -l /etc/grafana/tls/server.key
sudo -u grafana test -r /etc/grafana/tls/server.crt
sudo -u grafana test -r /etc/grafana/tls/server.key
ip -br -4 addr
```

| Symptom | Action |
|---|---|
| `cannot find SSL cert_file` | Check file existence and directory traversal; repeat TLS preflight. |
| `permission denied` | Check service identity and path permissions; do not make private keys world-readable. |
| Increasing `NRestarts` | Inspect previous invocations for the first fatal error; stop the loop before repair. |
| Active but no listener | Allow bounded startup time; inspect logs and health endpoint before restarting. |
| Plugin download 403 | Check approved network access and plugin policy; distinguish background failures from fatal startup errors. |
| Address already in use | Identify listener owner with `ss`; do not kill unknown processes. |
| Cannot assign requested address | Verify configured IP exists locally. |
| TLS trust or SAN failure | Check certificate chain, IP SAN and trust anchor; never use `curl -k` for acceptance. |

Observed installation incident: HTTPS was configured before the certificate and key existed. Grafana exited with status 1 and systemd restarted it repeatedly. After generating a lab self-signed certificate and granting read access, the listener appeared after approximately 30 seconds. Plugin HTTP 403 errors were separate. Listener and stable service state were observed; verified HTTPS health and client acceptance were not yet demonstrated.

Check configuration syntax, permissions, port conflicts and disk capacity before retrying. Record installed version, validation output, backup location and change result. Verify service recovery after an approved reboot. Review security advisories and test upgrades separately.
