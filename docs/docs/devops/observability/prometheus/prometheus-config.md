


# Prometheus Configuration

## Prometheus Config Structure


```text
/etc/prometheus/
├── prometheus.yml
│
├── scrape_configs/
│   ├── monitoring.yml
│   ├── infrastructure.yml
│   ├── database.yml
│   ├── network.yml
│   ├── container.yml
│   ├── application.yml
│   └── blackbox.yml
│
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
│
├── rules/
│   ├── monitoring.yml
│   ├── infrastructure.yml
│   ├── database.yml
│   ├── network.yml
│   ├── container.yml
│   ├── application.yml
│   └── blackbox.yml
│
├── recording_rules/
│   └── infrastructure.yml
│
├── certificates/
│   ├── ca.crt
│   ├── client.crt
│   └── client.key
│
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

**/etc/prometheus/prometheus.yml**
```yaml
# ============================================================
# Prometheus Main Configuration
# ============================================================

global:
  scrape_interval: 15s
  scrape_timeout: 10s
  evaluation_interval: 15s

  external_labels:
    monitor: "<MONITOR_NAME>"
    cluster: "<MONITORING_CLUSTER>"

# Alertmanager
alerting:
  alertmanagers:
    - scheme: http
      timeout: 10s
      static_configs:
        - targets:
            - "<ALERTMANAGER_HOST>:9093"

# Alerting and Recording Rules
rule_files:
  - "/etc/prometheus/rules/*.yml"
  - "/etc/prometheus/recording_rules/*.yml"

# Additional Scrape Configurations
scrape_config_files:
  - "/etc/prometheus/scrape_configs/*.yml"

# Inline Scrape Configurations
scrape_configs: []
```



## Scrape Configuration Files

### Monitoring

**/etc/prometheus/scrape_configs/monitoring.yml**

```yaml
# Prometheus Self Monitoring
- job_name: "prometheus"
  static_configs:
    - targets:
        - "localhost:9090"

# Alertmanager
- job_name: "alertmanager"
  static_configs:
    - targets:
        - "<ALERTMANAGER_HOST>:9093"

# Blackbox Exporter
- job_name: "blackbox-exporter"
  static_configs:
    - targets:
        - "<BLACKBOX_EXPORTER_HOST>:9115"
```


## targets

### Infrastructure
 
**/etc/prometheus/scrape_configs/infrastructure.yml**



rules



recording_rules



certificates



secrets