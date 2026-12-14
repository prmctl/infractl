# PostgreSQL Exporter Installation Runbook

## Purpose

Install and configure Prometheus PostgreSQL Exporter as a persistent systemd service for collecting PostgreSQL metrics.

## Prerequisites

- Ubuntu or Debian server with Linux AMD64 architecture.
- Running PostgreSQL instance with support for the `pg_monitor` role (PostgreSQL 10+; verify exporter version compatibility).
- Administrative access to the operating system and PostgreSQL.
- Network access to GitHub releases.
- PostgreSQL and the exporter are assumed to run on the same server.

## 1. Create a PostgreSQL Monitoring User

Connect to PostgreSQL:

```bash
sudo -u postgres psql
```

Create a dedicated monitoring role and grant the required permissions:

```sql
CREATE USER postgres_exporter;
GRANT pg_monitor TO postgres_exporter;
GRANT CONNECT ON DATABASE postgres TO postgres_exporter;
\password postgres_exporter
\q
```

Verify database connectivity using the monitoring user:

```sh
psql -h 127.0.0.1 -p 5432 -U postgres_exporter -d postgres -c 'SELECT 1;'
```

Do not grant superuser privileges to the monitoring role.

## 2. Download and Install PostgreSQL Exporter

Select an approved release from the [official releases page](https://github.com/prometheus-community/postgres_exporter/releases). Replace the version placeholder before running the commands.

```sh
cd /tmp
```

```sh
VERSION='<approved-version>'
```

```sh
wget "https://github.com/prometheus-community/postgres_exporter/releases/download/v${VERSION}/postgres_exporter-${VERSION}.linux-amd64.tar.gz"
```

Verify the archive against the official release checksum before extracting it.

```sh
tar -xzf "postgres_exporter-${VERSION}.linux-amd64.tar.gz"
```

```sh
cd "postgres_exporter-${VERSION}.linux-amd64"
```

```sh
sudo install -m 755 postgres_exporter /usr/local/bin/postgres_exporter
```

Verify the installation:

```bash
/usr/local/bin/postgres_exporter --version
```

## 3. Create a System User

Create a dedicated, non-login system account to run the exporter without root privileges:

```sh
sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin postgres_exporter
```

## 4. Configure Database Connection

Create a restricted environment file:

```sh
sudo install -d -m 750 /etc/postgres_exporter
```

```sh
sudo install -m 600 /dev/null /etc/postgres_exporter/exporter.env
```

```sh
sudo nano /etc/postgres_exporter/exporter.env
```

Add the following configuration:

```ini
DATA_SOURCE_URI=127.0.0.1:5432/postgres?sslmode=disable
DATA_SOURCE_USER=postgres_exporter
DATA_SOURCE_PASS='YourStrongPassword'
```

Replace the password with the credential configured in Step 1. Ensure special characters are escaped according to systemd EnvironmentFile syntax.

```sh
sudo chown root:root /etc/postgres_exporter/exporter.env
```

```sh
sudo chmod 600 /etc/postgres_exporter/exporter.env
```

SSL is disabled for this local connection only. Use TLS with certificate verification for remote database connections.

## 5. Configure the Systemd Service

Create the service unit:

```sh
sudo nano /etc/systemd/system/postgres_exporter.service
```

Add the following configuration:

```ini
[Unit]
Description=Prometheus PostgreSQL Exporter
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
User=postgres_exporter
Group=postgres_exporter
EnvironmentFile=/etc/postgres_exporter/exporter.env
ExecStart=/usr/local/bin/postgres_exporter --web.listen-address=0.0.0.0:9187
Restart=on-failure
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
```

Reload systemd and enable the service:

```sh
sudo systemctl daemon-reload
```

```sh
sudo systemctl enable --now postgres_exporter
```

```sh
sudo systemctl status postgres_exporter --no-pager
```

Expected service state: `active (running)`.

## 6. Validate the Exporter

Verify the metrics endpoint and database connectivity:

```bash
curl -fsS http://127.0.0.1:9187/metrics | grep '^pg_up '
```

Expected output:

```text
pg_up 1
```

A value of `0` indicates that the exporter cannot successfully connect to PostgreSQL.

Verify the listening port:

```sh
sudo ss -lntp | grep ':9187'
```

If validation fails, inspect the service logs and verify database credentials and `pg_hba.conf` rules:

```sh
sudo journalctl -u postgres_exporter -n 100 --no-pager
```

## 7. Configure Firewall Access

If Prometheus runs on a separate server and UFW is enabled, restrict access to TCP port 9187 to the Prometheus server IP.

```sh
sudo ufw allow from 192.168.1.100 to any port 9187 proto tcp
```

```sh
sudo ufw status numbered
```

Replace `192.168.1.100` with the actual Prometheus server IP. Ensure no broader firewall rule exposes port 9187. Restrict access before exposing the service on an untrusted network.

If Prometheus runs on the same server, use the loopback interface instead by updating `ExecStart` in the systemd unit:

```ini
ExecStart=/usr/local/bin/postgres_exporter --web.listen-address=127.0.0.1:9187
```

Apply the change:

```bash
sudo systemctl daemon-reload
```

```sh
sudo systemctl restart postgres_exporter
```

The metrics endpoint should not be publicly accessible.

