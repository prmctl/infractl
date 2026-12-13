# NGINX Prometheus Exporter --- Installation Runbook



## 1. Enable NGINX Stub Status

Create `/etc/nginx/conf.d/stub_status.conf`:

``` nginx
server {
    listen 127.0.0.1:8080;
    server_name localhost;

    location = /stub_status {
        stub_status;
        allow 127.0.0.1;
        deny all;
    }
}
```

Validate and reload NGINX:

``` sh
sudo nginx -t && sudo systemctl reload nginx
curl -fsS http://127.0.0.1:8080/stub_status
```

## 2. Download and Install the Exporter

``` sh
cd /tmp
VERSION=1.5.3
wget https://github.com/nginx/nginx-prometheus-exporter/releases/download/v${VERSION}/nginx-prometheus-exporter_${VERSION}_linux_amd64.tar.gz
tar -xzf nginx-prometheus-exporter_${VERSION}_linux_amd64.tar.gz
sudo install -m 755 nginx-prometheus-exporter /usr/local/bin/nginx-prometheus-exporter
nginx-prometheus-exporter --version
```

## 3. Create a Dedicated Service Account

``` bash
sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin nginx_exporter
```

## 4. Configure the Systemd Service

Create `/etc/systemd/system/nginx-exporter.service`:

``` ini
[Unit]
Description=NGINX Prometheus Exporter
After=network-online.target nginx.service
Wants=network-online.target

[Service]
Type=simple
User=nginx_exporter
Group=nginx_exporter
ExecStart=/usr/local/bin/nginx-prometheus-exporter \
    --nginx.scrape-uri=http://127.0.0.1:8080/stub_status \
    --web.listen-address=:9113 \
    --web.telemetry-path=/metrics
Restart=always
RestartSec=5
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
```

Enable and start the service:

``` sh
sudo systemctl daemon-reload
sudo systemctl enable --now nginx-exporter
sudo systemctl status nginx-exporter --no-pager
```

## 5. Verify Local Metrics

``` sh
curl -fsS http://127.0.0.1:9113/metrics | grep '^nginx_'
```

Expected: `nginx_up 1` and NGINX connection and request metrics.

## 6. Allow Network Access

Check the firewall:

``` sh
sudo ufw status verbose
```

If UFW is active, allow the trusted LAN (assuming a `/24` subnet):

``` sh
sudo ufw allow from 192.168.1.0/24 to any port 9113 proto tcp
```

Alternatively, restrict access to the Prometheus server IP instead of the entire subnet. Ensure no broader firewall rule exposes port 9113. Keep port 8080 bound to localhost.

From another machine on the network:

``` sh
curl -fsS http://192.168.1.3:9113/metrics
```


## 7. Troubleshooting

``` sh
sudo journalctl -u nginx-exporter -n 50 --no-pager
sudo ss -lntp | grep -E ':9113|:8080'
curl -fsS http://127.0.0.1:8080/stub_status
```

-   `nginx_up 0`: Check the NGINX stub status endpoint and exporter scrape URI.
-   Remote connection failure: Check the listener, firewall, and network connectivity.
-   Prometheus target DOWN: Verify the target address and connectivity from the Prometheus server.

