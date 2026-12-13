# Certbot + Nginx — SSL/TLS Runbook


##  Installation

Debian / Ubuntu:

```bash
sudo apt update
sudo apt install certbot python3-certbot-nginx
```

Verify installation:

```bash
certbot --version
sudo certbot plugins
```

## Get SSL Certificate

### Method 1 — Nginx (HTTP-01)

#### Prerequisites

- Domain DNS points to the public IP.
- TCP port 80 is publicly accessible.
- Nginx is running.
- Domain is configured in Nginx.

#### Pre-check

```bash
dig +short A example.com
dig +short AAAA example.com
sudo nginx -t
sudo systemctl status nginx
```

#### Issue Certificate

Obtain SSL, configure Nginx, and enable HTTPS redirection.

```bash
sudo certbot --nginx -d example.com --redirect
```

Multiple domains:

```bash
sudo certbot --nginx -d example.com -d www.example.com --redirect
```

#### Validate

```bash
sudo nginx -t
sudo systemctl reload nginx
curl -I https://example.com
```

###  Method 2 — Standalone (HTTP-01)

#### Prerequisites

- Domain DNS points to the public IP.
- TCP port 80 is publicly accessible.
- No process is listening on port 80.

#### Pre-check

```bash
sudo ss -ltnp 'sport = :80'
```

#### Issue Certificate

```bash
sudo certbot certonly --standalone -d example.com
```

If Nginx is already using port 80, stop it temporarily.

**Warning:** Stopping Nginx causes service downtime.

```bash
sudo systemctl stop nginx
sudo certbot certonly --standalone -d example.com
sudo systemctl start nginx
```

#### Post-check

```bash
sudo certbot certificates
```

Configure the certificate manually in Nginx if required. See Section 6.

#### Renewal Requirement

Port 80 must be available during renewal.

If Nginx occupies port 80, renewal requires appropriate pre/post hooks or migration to another validation method.

###  Method 3 — DNS Challenge (DNS-01)

#### Prerequisites

- Access to the domain's public DNS zone.
- Ability to create TXT records.
- Outbound internet connectivity.

No public server IP or inbound port forwarding is required for certificate validation.

#### Issue Certificate — Single Domain

```bash
sudo certbot certonly --manual --preferred-challenges dns -d example.com
```

#### Issue Certificate — Multiple Domains

```bash
sudo certbot certonly --manual --preferred-challenges dns -d example.com -d app.example.com
```

#### Issue Certificate — Wildcard

```bash
sudo certbot certonly --manual --preferred-challenges dns -d example.com -d '*.example.com'
```

#### Create DNS TXT Record

Certbot will provide the required TXT record.

| Field | Value |
|---|---|
| Type | TXT |
| Name | _acme-challenge.example.com |
| Value | Token provided by Certbot |
| TTL | 300 or provider minimum |

#### Verify DNS Propagation

```bash
dig +short TXT _acme-challenge.example.com @1.1.1.1
```

Check another public resolver:

```bash
dig +short TXT _acme-challenge.example.com @8.8.8.8
```

Check authoritative DNS servers:

```bash
dig +short NS example.com
```

```bash
dig TXT _acme-challenge.example.com @ns1.example.net
```

Replace `ns1.example.net` with an actual authoritative DNS server.

Once the correct TXT value is visible, press Enter in Certbot.

If multiple TXT values are requested for the same record, keep all required values until validation completes.

#### Post-check

```bash
sudo certbot certificates
```

Remove the temporary TXT records after successful issuance.

#### Renewal Requirement

Manual DNS-01 certificates require manual renewal and new TXT records.

To renew a certificate issued using manual DNS:

```bash
sudo certbot certonly --manual --preferred-challenges dns --cert-name example.com -d example.com
```

Use the original certificate name and complete domain list.

For automatic renewal, use a compatible DNS API plugin or custom authentication and cleanup hooks.

##  Manual Nginx SSL Configuration

Required for certificates issued using `certonly` when Nginx serves HTTPS.

### Certificate Paths

```bash
sudo certbot certificates
```

Default paths:

```text
/etc/letsencrypt/live/example.com/fullchain.pem
/etc/letsencrypt/live/example.com/privkey.pem
```

### Nginx Configuration

```nginx
server {
    listen 80;
    server_name example.com;

    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name example.com;

    ssl_certificate /etc/letsencrypt/live/example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;

    ssl_protocols TLSv1.2 TLSv1.3;

    # Application configuration
}
```

### Apply Configuration

```bash
sudo nginx -t && sudo systemctl reload nginx
```

### Verify HTTPS

```bash
curl -I https://example.com
```

##  Automatic Renewal

### Enable Renewal Timer

```bash
sudo systemctl enable --now certbot.timer
```

### Check Timer Status

```bash
systemctl status certbot.timer
```

### Check Next Execution

```bash
systemctl list-timers --all | grep certbot
```

### Test Renewal

```bash
sudo certbot renew --dry-run
```

### Run Renewal Manually

Renew all eligible certificates:

```bash
sudo certbot renew
```

Renew a specific certificate if due:

```bash
sudo certbot renew --cert-name example.com
```

Manual DNS certificates require manual intervention unless authentication hooks are configured.

##  Renewal Deploy Hook

Use a deploy hook to reload Nginx after successful renewal of certificates managed manually.

### Create Hook

```bash
sudo mkdir -p /etc/letsencrypt/renewal-hooks/deploy
sudo nano /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
```

Script content:

```bash
nginx -t && systemctl reload nginx
```

### Set Permissions

```bash
sudo chmod 755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
```

### Test Hook

```bash
sudo /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
```

### Test Renewal with Hooks

```bash
sudo certbot renew --dry-run --run-deploy-hooks
```

##  Certificate Management

### List Certificates

```bash
sudo certbot certificates
```

### Check Local Certificate Expiration

```bash
sudo openssl x509 -in /etc/letsencrypt/live/example.com/fullchain.pem -noout -dates
```

### Check Live Certificate

```bash
echo | openssl s_client -connect example.com:443 -servername example.com 2>/dev/null | openssl x509 -noout -subject -issuer -dates
```

### Inspect Certificate Domains (SAN)

```bash
sudo openssl x509 -in /etc/letsencrypt/live/example.com/fullchain.pem -noout -ext subjectAltName
```

### Delete Certificate

Remove all Nginx references to the certificate before deletion.

```bash
sudo certbot delete --cert-name example.com
```

### Revoke Certificate

Use when revocation is required, such as private key compromise.

```bash
sudo certbot revoke --cert-path /etc/letsencrypt/live/example.com/cert.pem
```

##  Troubleshooting

### Check Certbot Logs

```bash
sudo tail -n 50 /var/log/letsencrypt/letsencrypt.log
```

### Check Renewal Service Logs

```bash
sudo journalctl -u certbot.service -n 50
```

### Check Nginx Logs

```bash
sudo tail -n 50 /var/log/nginx/error.log
```

### Check Listening Ports

```bash
sudo ss -ltnp '( sport = :80 or sport = :443 )'
```

### Common Errors

| Error | Action |
|---|---|
| Connection timeout | Check firewall, NAT, DNS and public port 80 |
| Unauthorized / 404 | Check Nginx virtual host and challenge routing |
| Address already in use | Check processes listening on port 80 |
| NXDOMAIN | Check public DNS records |
| Incorrect TXT record | Check TXT name, value and propagation |
| Wildcard validation failed | Use DNS-01 |
| Renewal failed | Check Certbot logs and validation method |
| Expired certificate still served | Check Nginx paths and reload service |
| IPv6 validation failed | Check AAAA record and IPv6 connectivity |
| Rate limit exceeded | Wait for the applicable rate limit to reset |


##  Quick Reference

### Nginx

```bash
sudo certbot --nginx -d example.com --redirect
```

### Standalone

```bash
sudo certbot certonly --standalone -d example.com
```

### DNS Challenge

```bash
sudo certbot certonly --manual --preferred-challenges dns -d example.com
```

### Wildcard

```bash
sudo certbot certonly --manual --preferred-challenges dns -d example.com -d '*.example.com'
```

### List Certificates

```bash
sudo certbot certificates
```

### Test Renewal

```bash
sudo certbot renew --dry-run
```

### Renew

```bash
sudo certbot renew
```

### Reload Nginx

```bash
sudo nginx -t && sudo systemctl reload nginx
```

##  Operational Notes

- HTTP-01 requires public access to TCP port 80.
- DNS-01 does not require inbound ports 80 or 443 for validation.
- HTTPS clients still require access to the HTTPS service.
- Wildcard certificates cover only one level of subdomains.
- Include the root domain separately when requesting wildcard certificates.
- Manual DNS validation does not support unattended renewal without hooks.
- Standalone renewal requires an available port 80.
- Do not create an additional cron job when the Certbot renewal timer is active.
- Avoid unnecessary forced renewals to prevent rate-limit issues.
- Never expose certificate private keys.
- Always verify actual certificate paths using `certbot certificates`.