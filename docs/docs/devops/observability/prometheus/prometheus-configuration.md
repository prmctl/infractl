# Prometheus Configuration

A product-agnostic reference for modular Prometheus monitoring. Replace all placeholders, enable only required jobs, and validate configurations before deployment. Paths assume a Linux deployment; mount equivalent paths inside containers. Use a Prometheus release supporting `scrape_config_files` (introduced in 2.43).

## Prometheus Config Structure

Separates scrape jobs, target inventories, alerting rules, recording rules, certificates, and secrets to simplify maintenance and version control.

```text
/etc/prometheus/
├── prometheus.yml
├── scrape_configs/
│   ├── monitoring.yml
│   ├── infrastructure.yml
│   ├── database.yml
│   ├── network.yml
│   ├── container.yml
│   ├── application.yml
│   └── blackbox.yml
├── targets/
│   ├── infrastructure/
│   │   ├── node-exporter.yml
│   │   ├── node-exporter-https.yml
│   │   └── windows-exporter.yml
│   ├── database/
│   │   ├── mysql-exporter.yml
│   │   ├── postgres-exporter.yml
│   │   ├── redis-exporter.yml
│   │   └── mongodb-exporter.yml
│   ├── network/
│   │   ├── openvpn-exporter.yml
│   │   ├── nginx-exporter.yml
│   │   ├── haproxy-exporter.yml
│   │   └── snmp-exporter.yml
│   ├── container/
│   │   ├── cadvisor.yml
│   │   └── docker-engine.yml
│   ├── application/
│   │   ├── application.yml
│   │   ├── rabbitmq.yml
│   │   ├── kafka-exporter.yml
│   │   └── jaeger.yml
│   └── blackbox/
│       ├── http.yml
│       ├── tcp.yml
│       ├── icmp.yml
│       └── dns.yml
├── rules/
│   ├── monitoring.yml
│   ├── infrastructure.yml
│   ├── database.yml
│   ├── network.yml
│   ├── container.yml
│   ├── application.yml
│   └── blackbox.yml
├── recording_rules/
│   └── infrastructure.yml
├── certificates/
│   ├── ca.crt
│   ├── client.crt
│   └── client.key
└── secrets/
    ├── exporter-password
    └── exporter-token

/etc/alertmanager/
└── alertmanager.yml

/etc/blackbox_exporter/
└── blackbox.yml

/etc/snmp_exporter/
└── snmp.yml

/etc/mysqld_exporter/
└── .my.cnf
```

## Main Config File

Defines global collection intervals, external labels, Alertmanager endpoints, and paths to modular configuration files.

**File:** `/etc/prometheus/prometheus.yml`

```yaml
global:
  scrape_interval: 15s
  scrape_timeout: 10s
  evaluation_interval: 15s
  external_labels:
    monitor: "<MONITOR_NAME>"
    cluster: "<MONITORING_CLUSTER>"

alerting:
  alertmanagers:
    - scheme: http
      timeout: 10s
      static_configs:
        - targets: ["<ALERTMANAGER_HOST>:9093"]

rule_files:
  - "/etc/prometheus/rules/*.yml"
  - "/etc/prometheus/recording_rules/*.yml"

scrape_config_files:
  - "/etc/prometheus/scrape_configs/*.yml"

scrape_configs: []
```

## Scrape Configuration Files

Define how Prometheus collects metrics, including intervals, protocols, authentication and service discovery. Each file contains a YAML list of scrape jobs.

### Monitoring

Monitors Prometheus and the monitoring stack itself. Remove optional jobs if their components are not deployed.

**File:** `/etc/prometheus/scrape_configs/monitoring.yml`

```yaml
- job_name: "prometheus"
  static_configs:
    - targets: ["localhost:9090"]

- job_name: "alertmanager"
  static_configs:
    - targets: ["<ALERTMANAGER_HOST>:9093"]

- job_name: "blackbox-exporter"
  static_configs:
    - targets: ["<BLACKBOX_EXPORTER_HOST>:9115"]
```

### Infrastructure

Collects operating system and host resource metrics.

**File:** `/etc/prometheus/scrape_configs/infrastructure.yml`

```yaml
- job_name: "node-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/infrastructure/node-exporter.yml"
      refresh_interval: 1m

- job_name: "node-exporter-https"
  scheme: https
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  tls_config:
    insecure_skip_verify: false
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/infrastructure/node-exporter-https.yml"
      refresh_interval: 1m

- job_name: "windows-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/infrastructure/windows-exporter.yml"
      refresh_interval: 1m
```

### Database

Collects database availability, performance and resource metrics.

**File:** `/etc/prometheus/scrape_configs/database.yml`

```yaml
- job_name: "mysql-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/database/mysql-exporter.yml"
      refresh_interval: 1m

- job_name: "postgres-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/database/postgres-exporter.yml"
      refresh_interval: 1m

- job_name: "redis-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/database/redis-exporter.yml"
      refresh_interval: 1m

- job_name: "mongodb-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/database/mongodb-exporter.yml"
      refresh_interval: 1m
```

### Network

Collects VPN, proxy and network device metrics.

**File:** `/etc/prometheus/scrape_configs/network.yml`

```yaml
- job_name: "openvpn-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/network/openvpn-exporter.yml"
      refresh_interval: 1m

- job_name: "nginx-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/network/nginx-exporter.yml"
      refresh_interval: 1m

- job_name: "haproxy-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/network/haproxy-exporter.yml"
      refresh_interval: 1m

- job_name: "snmp-exporter"
  scheme: http
  metrics_path: /snmp
  scrape_interval: 60s
  scrape_timeout: 15s
  params:
    module: ["if_mib"]
    auth: ["network_v3"]
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/network/snmp-exporter.yml"
      refresh_interval: 1m
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: "<SNMP_EXPORTER_HOST>:9116"
```

### Container

Collects container and Docker daemon metrics.

**File:** `/etc/prometheus/scrape_configs/container.yml`

```yaml
- job_name: "cadvisor"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/container/cadvisor.yml"
      refresh_interval: 1m

- job_name: "docker-engine"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/container/docker-engine.yml"
      refresh_interval: 1m
```

### Application

Collects application, messaging and tracing component metrics.

**File:** `/etc/prometheus/scrape_configs/application.yml`

```yaml
- job_name: "application"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/application/application.yml"
      refresh_interval: 1m

- job_name: "rabbitmq"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/application/rabbitmq.yml"
      refresh_interval: 1m

- job_name: "kafka-exporter"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/application/kafka-exporter.yml"
      refresh_interval: 1m

- job_name: "jaeger"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/application/jaeger.yml"
      refresh_interval: 1m
```

### Blackbox

Probes endpoint availability using HTTP, TCP, ICMP and DNS.

**File:** `/etc/prometheus/scrape_configs/blackbox.yml`

```yaml
- job_name: "blackbox-http"
  scheme: http
  metrics_path: /probe
  scrape_interval: 60s
  scrape_timeout: 15s
  params:
    module: ["http_2xx"]
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/blackbox/http.yml"
      refresh_interval: 1m
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: "<BLACKBOX_EXPORTER_HOST>:9115"

- job_name: "blackbox-tcp"
  scheme: http
  metrics_path: /probe
  scrape_interval: 60s
  scrape_timeout: 15s
  params:
    module: ["tcp_connect"]
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/blackbox/tcp.yml"
      refresh_interval: 1m
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: "<BLACKBOX_EXPORTER_HOST>:9115"

- job_name: "blackbox-icmp"
  scheme: http
  metrics_path: /probe
  scrape_interval: 60s
  scrape_timeout: 15s
  params:
    module: ["icmp"]
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/blackbox/icmp.yml"
      refresh_interval: 1m
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: "<BLACKBOX_EXPORTER_HOST>:9115"

- job_name: "blackbox-dns"
  scheme: http
  metrics_path: /probe
  scrape_interval: 60s
  scrape_timeout: 15s
  params:
    module: ["dns_udp"]
  file_sd_configs:
    - files:
        - "/etc/prometheus/targets/blackbox/dns.yml"
      refresh_interval: 1m
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: "<BLACKBOX_EXPORTER_HOST>:9115"
```

## Targets

Stores endpoint inventories independently of scrape jobs. File-based discovery automatically detects changes. Use `[]` for unused target files; avoid duplicate endpoints and keep labels consistent.

### Infrastructure

Collects operating system and host resource metrics. The following files define the corresponding targets.

#### node-exporter

Defines node-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/infrastructure/node-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9100"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "linux"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### node-exporter-https

Defines node-exporter-https monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/infrastructure/node-exporter-https.yml`

```yaml
- targets:
    - "<EXPORTER_DOMAIN>:443"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "linux"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### windows-exporter

Defines windows-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/infrastructure/windows-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9182"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "windows"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

### Database

Collects database availability, performance and resource metrics. The following files define the corresponding targets.

#### mysql-exporter

Defines mysql-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/database/mysql-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9104"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "mysql"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### postgres-exporter

Defines postgres-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/database/postgres-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9187"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "postgresql"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### redis-exporter

Defines redis-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/database/redis-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9121"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "redis"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### mongodb-exporter

Defines mongodb-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/database/mongodb-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9216"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "mongodb"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

### Network

Collects VPN, proxy and network device metrics. The following files define the corresponding targets.

#### openvpn-exporter

Defines openvpn-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/network/openvpn-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9176"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "openvpn"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### nginx-exporter

Defines nginx-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/network/nginx-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9113"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "nginx"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### haproxy-exporter

Defines haproxy-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/network/haproxy-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9101"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "haproxy"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### snmp-exporter

Defines snmp-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/network/snmp-exporter.yml`

```yaml
- targets:
    - "<DEVICE_HOST>"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "snmp"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

### Container

Collects container and Docker daemon metrics. The following files define the corresponding targets.

#### cadvisor

Defines cadvisor monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/container/cadvisor.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:8080"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "cadvisor"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### docker-engine

Defines docker-engine monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/container/docker-engine.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9323"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "docker"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

### Application

Collects application, messaging and tracing component metrics. The following files define the corresponding targets.

#### application

Defines application monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/application/application.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:<METRICS_PORT>"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "<SERVICE_NAME>"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### rabbitmq

Defines rabbitmq monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/application/rabbitmq.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:15692"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "rabbitmq"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### kafka-exporter

Defines kafka-exporter monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/application/kafka-exporter.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:9308"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "kafka"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

#### jaeger

Defines jaeger monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/application/jaeger.yml`

```yaml
- targets:
    - "<EXPORTER_HOST>:<METRICS_PORT>"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "jaeger"
    team: "<TEAM_NAME>"
    hostname: "<HOSTNAME>"
```

### Blackbox

Probes endpoint availability using HTTP, TCP, ICMP and DNS. The following files define the corresponding targets.

#### http

Defines http monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/blackbox/http.yml`

```yaml
- targets:
    - "https://example.com"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "http"
    team: "<TEAM_NAME>"
```

#### tcp

Defines tcp monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/blackbox/tcp.yml`

```yaml
- targets:
    - "<SERVICE_HOST>:<SERVICE_PORT>"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "tcp"
    team: "<TEAM_NAME>"
```

#### icmp

Defines icmp monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/blackbox/icmp.yml`

```yaml
- targets:
    - "<HOST_OR_IP>"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "icmp"
    team: "<TEAM_NAME>"
```

#### dns

Defines dns monitoring destinations and their identifying labels.

**File:** `/etc/prometheus/targets/blackbox/dns.yml`

```yaml
- targets:
    - "<DNS_SERVER>:53"
  labels:
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "dns"
    team: "<TEAM_NAME>"
```

## Alerting Rules

Evaluate PromQL expressions periodically and send firing alerts to Alertmanager. Thresholds are examples and must be tuned to service objectives.

### Monitoring Alerts

Defines monitoring alert conditions.

**File:** `/etc/prometheus/rules/monitoring.yml`

```yaml
groups:
- name: monitoring-alerts
  rules:
  - alert: TargetDown
    expr: up == 0
    for: 5m
    labels:
      severity: critical
    annotations:
      summary: Scrape failed for {{ $labels.instance }}.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: PrometheusReloadFailed
    expr: prometheus_config_last_reload_successful == 0
    for: 2m
    labels:
      severity: critical
    annotations:
      summary: Configuration reload failed.
      description: 'Affected target: {{ $labels.instance }}'
```

### Infrastructure Alerts

Defines infrastructure alert conditions.

**File:** `/etc/prometheus/rules/infrastructure.yml`

```yaml
groups:
- name: infrastructure-alerts
  rules:
  - alert: HighCPUUsage
    expr: 100 * (1 - avg without (cpu, mode) (rate(node_cpu_seconds_total{mode="idle"}[5m]))) > 85
    for: 10m
    labels:
      severity: warning
    annotations:
      summary: CPU usage exceeds 85%.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: HighMemoryUsage
    expr: 100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) > 90
    for: 5m
    labels:
      severity: warning
    annotations:
      summary: Memory usage exceeds 90%.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: HighDiskUsage
    expr: 100 * (1 - node_filesystem_avail_bytes{fstype!~"tmpfs|devtmpfs|overlay|squashfs",device!=""} / node_filesystem_size_bytes{fstype!~"tmpfs|devtmpfs|overlay|squashfs",device!=""}) > 85 and node_filesystem_readonly == 0
    for: 10m
    labels:
      severity: warning
    annotations:
      summary: Disk usage exceeds 85%.
      description: 'Affected target: {{ $labels.instance }}'
```

### Database Alerts

Defines database alert conditions.

**File:** `/etc/prometheus/rules/database.yml`

```yaml
groups:
- name: database-alerts
  rules:
  - alert: MySQLDown
    expr: mysql_up == 0
    for: 2m
    labels:
      severity: critical
    annotations:
      summary: MySQL is unavailable.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: PostgreSQLDown
    expr: pg_up == 0
    for: 2m
    labels:
      severity: critical
    annotations:
      summary: PostgreSQL is unavailable.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: RedisDown
    expr: redis_up == 0
    for: 2m
    labels:
      severity: critical
    annotations:
      summary: Redis is unavailable.
      description: 'Affected target: {{ $labels.instance }}'
```

### Network Alerts

Defines network alert conditions.

**File:** `/etc/prometheus/rules/network.yml`

```yaml
groups:
- name: network-alerts
  rules:
  - alert: NginxDown
    expr: nginx_up == 0
    for: 2m
    labels:
      severity: critical
    annotations:
      summary: Nginx is unavailable.
      description: 'Affected target: {{ $labels.instance }}'
```

### Container Alerts

Reserved for workload-specific alerts; add rules based on available metrics and service objectives.

**File:** `/etc/prometheus/rules/container.yml`

```yaml
groups:
- name: container-alerts
  rules: []
```

### Application Alerts

Reserved for workload-specific alerts; add rules based on available metrics and service objectives.

**File:** `/etc/prometheus/rules/application.yml`

```yaml
groups:
- name: application-alerts
  rules: []
```

### Blackbox Alerts

Defines blackbox alert conditions.

**File:** `/etc/prometheus/rules/blackbox.yml`

```yaml
groups:
- name: blackbox-alerts
  rules:
  - alert: EndpointDown
    expr: probe_success == 0
    for: 5m
    labels:
      severity: critical
    annotations:
      summary: Endpoint probe failed.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: SSLCertificateExpiring
    expr: (probe_ssl_earliest_cert_expiry - time()) / 86400 < 30 and (probe_ssl_earliest_cert_expiry - time()) / 86400 >= 7
    for: 10m
    labels:
      severity: warning
    annotations:
      summary: Certificate expires within 30 days.
      description: 'Affected target: {{ $labels.instance }}'
  - alert: SSLCertificateExpiringCritical
    expr: (probe_ssl_earliest_cert_expiry - time()) / 86400 < 7
    for: 5m
    labels:
      severity: critical
    annotations:
      summary: Certificate expires within 7 days.
      description: 'Affected target: {{ $labels.instance }}'
```

## Recording Rules

Precompute frequently used expressions to reduce query cost and provide reusable metrics.

**File:** `/etc/prometheus/recording_rules/infrastructure.yml`

```yaml
groups:
  - name: infrastructure-recording-rules
    interval: 30s
    rules:
      - record: instance:node_cpu_utilization:ratio
        expr: 1 - avg without (cpu, mode) (rate(node_cpu_seconds_total{mode="idle"}[5m]))
      - record: instance:node_memory_utilization:ratio
        expr: 1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes
```

## Certificates

Stores trusted CA certificates and optional client certificates for encrypted and mutually authenticated connections. Provision real PEM files; never use dummy certificates in production.

| Path | Purpose |
|---|---|
| `/etc/prometheus/certificates/ca.crt` | Trusted CA certificate |
| `/etc/prometheus/certificates/client.crt` | Client certificate for mTLS |
| `/etc/prometheus/certificates/client.key` | Private client key; restrict access |

### TLS Configuration

Add this optional fragment to a scrape job when mutual TLS is required. Omit client certificate and key for ordinary server TLS.

**File:** `/etc/prometheus/scrape_configs/<CATEGORY>.yml (job fragment)`

```yaml
scheme: https
tls_config:
  ca_file: /etc/prometheus/certificates/ca.crt
  cert_file: /etc/prometheus/certificates/client.crt
  key_file: /etc/prometheus/certificates/client.key
  insecure_skip_verify: false
```

## Secrets

Stores credentials outside version-controlled YAML. Provision files using a secret manager or restricted deployment process; grant read access only to the service account.

### exporter-password

Contains only the secret value, without YAML keys or quotes.

**File:** `/etc/prometheus/secrets/exporter-password`

```text
<PASSWORD>
```

### exporter-token

Contains only the secret value, without YAML keys or quotes.

**File:** `/etc/prometheus/secrets/exporter-token`

```text
<TOKEN>
```

### Authentication

Choose one authentication method per scrape job. Use HTTPS to protect credentials in transit.

**File:** `/etc/prometheus/scrape_configs/<CATEGORY>.yml (basic auth fragment)`

```yaml
basic_auth:
  username: "<USERNAME>"
  password_file: /etc/prometheus/secrets/exporter-password
```

**File:** `/etc/prometheus/scrape_configs/<CATEGORY>.yml (bearer token fragment)`

```yaml
authorization:
  type: Bearer
  credentials_file: /etc/prometheus/secrets/exporter-token
```

## Blackbox Exporter Configuration

Defines probe modules referenced by the Blackbox scrape jobs. ICMP requires appropriate OS permissions; DNS query_name must match the intended test.

**File:** `/etc/blackbox_exporter/blackbox.yml`

```yaml
modules:
  http_2xx:
    prober: http
    timeout: 10s
    http:
      method: GET
      follow_redirects: true
      preferred_ip_protocol: ip4
      tls_config:
        insecure_skip_verify: false
  tcp_connect:
    prober: tcp
    timeout: 5s
  icmp:
    prober: icmp
    timeout: 5s
    icmp:
      preferred_ip_protocol: ip4
  dns_udp:
    prober: dns
    timeout: 5s
    dns:
      transport_protocol: udp
      query_name: example.com
      query_type: A
      valid_rcodes: [NOERROR]
```

## Alertmanager Configuration

Groups, routes and delivers alerts. This example uses a generic webhook receiver; replace it with the required notification integration.

**File:** `/etc/alertmanager/alertmanager.yml`

```yaml
global:
  resolve_timeout: 5m
route:
  receiver: default
  group_by: [alertname, project, env]
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  routes:
    - receiver: critical
      matchers: ['severity="critical"']
      repeat_interval: 1h
receivers:
  - name: default
    webhook_configs:
      - url: "https://<WEBHOOK_HOST>/<DEFAULT_PATH>"
        send_resolved: true
  - name: critical
    webhook_configs:
      - url: "https://<WEBHOOK_HOST>/<CRITICAL_PATH>"
        send_resolved: true
```

## SNMP Exporter Configuration

Defines SNMP authentication and device metric modules. Generate the complete snmp.yml using the generator matching the installed exporter version and device MIBs. The following is an authentication fragment only; the generated if_mib module is also required.

**File:** `/etc/snmp_exporter/snmp.yml (fragment)`

```yaml
auths:
  network_v3:
    version: 3
    username: "<SNMP_USERNAME>"
    security_level: authPriv
    password: "<AUTH_PASSWORD>"
    auth_protocol: SHA
    priv_protocol: AES
    priv_password: "<PRIV_PASSWORD>"
```

## MySQL Exporter Configuration

Provides database connection credentials to a dedicated exporter. Use a least-privilege monitoring account and restrict access to this file.

**File:** `/etc/mysqld_exporter/.my.cnf`

```ini
[client]
user=prometheus
password=<MYSQL_EXPORTER_PASSWORD>
host=<MYSQL_HOST>
port=3306
```

Start the exporter with `--config.my-cnf=/etc/mysqld_exporter/.my.cnf`.

## Adding New Exporters

Use a direct scrape job for exporters exposing their own metrics endpoint. For multi-target exporters, use the SNMP or Blackbox pattern and adapt the probe path and parameters to the exporter API.

**File:** `/etc/prometheus/scrape_configs/<CATEGORY>.yml (additional job)`

```yaml
- job_name: "<EXPORTER_NAME>"
  scheme: http
  metrics_path: /metrics
  scrape_interval: 30s
  scrape_timeout: 10s
  file_sd_configs:
    - files: ["/etc/prometheus/targets/<CATEGORY>/<EXPORTER_NAME>.yml"]
```

**File:** `/etc/prometheus/targets/<CATEGORY>/<EXPORTER_NAME>.yml`

```yaml
- targets: ["<EXPORTER_HOST>:<EXPORTER_PORT>"]
  labels:
    hostname: "<HOSTNAME>"
    project: "<PROJECT_NAME>"
    env: "<ENVIRONMENT>"
    service: "<SERVICE_NAME>"
    team: "<TEAM_NAME>"
```

## Validation and Reload

Validate the deployed configuration using tools matching the installed versions before reloading. Run commands inside the appropriate container when applicable.

```bash
promtool check config /etc/prometheus/prometheus.yml
promtool check rules /etc/prometheus/rules/*.yml
promtool check rules /etc/prometheus/recording_rules/*.yml
amtool check-config /etc/alertmanager/alertmanager.yml

# If the systemd unit supports reload:
sudo systemctl reload prometheus

# Alternative: requires --web.enable-lifecycle
curl -f -X POST http://localhost:9090/-/reload
```

Target inventory changes are discovered automatically. Changes to scrape jobs, main configuration and rules require a reload unless automatic configuration reload is explicitly supported and enabled. Exporter configuration changes require component-specific reload or restart. Inspect `/targets` and `/rules` after deployment.

## Operational Notes

Apply these conventions consistently across deployments.

- Use kebab-case for jobs and filenames, snake_case for label keys, and PascalCase for alerts.
- Use `production`, `staging`, or `development` for environment labels.
- Verify exporter ports, metric names, and paths against the installed implementation; OpenVPN and HAProxy ports are illustrative.
- `up` measures scrape success, not necessarily backend health; use exporter-specific health metrics or `probe_success` as appropriate.
- Keep secrets and private keys out of Git; restrict network access to monitoring endpoints.
- Use a unique job name for each scrape configuration.
- This reference has not been validated with a running Prometheus instance.

## References

Official documentation for adapting and maintaining the configuration.

- [Prometheus configuration](https://prometheus.io/docs/prometheus/latest/configuration/configuration/)
- [Exporters](https://prometheus.io/docs/instrumenting/exporters/)
- [Alertmanager](https://prometheus.io/docs/alerting/latest/configuration/)
- [Blackbox Exporter](https://github.com/prometheus/blackbox_exporter)
- [SNMP Exporter](https://github.com/prometheus/snmp_exporter)
- [MySQL Exporter](https://github.com/prometheus/mysqld_exporter)
