# Certbot + Nginx Cheat Sheet

## Install
Install Certbot and the Nginx plugin (Debian/Ubuntu).
```bash
sudo apt install certbot python3-certbot-nginx
```

## Prerequisites
- Point the domain's DNS record to the public IP.
- Forward TCP ports 80 and 443 to Nginx.
- Configure the domain in Nginx before requesting SSL.

## Validate Nginx
Check and reload the configuration.
```bash
sudo nginx -t && sudo systemctl reload nginx
```

## Issue SSL
Obtain a certificate, configure HTTPS, and redirect HTTP to HTTPS.
```bash
sudo certbot --nginx -d example.com --redirect
```

## Automatic Renewal
Enable the scheduled renewal service.
```bash
sudo systemctl enable --now certbot.timer
```

## Check Renewal Schedule
Show the timer status and next execution.
```bash
systemctl status certbot.timer
systemctl list-timers --all | grep certbot
```

## Test Renewal
Simulate renewal without replacing live certificates.
```bash
sudo certbot renew --dry-run
```

## Manual Renewal
Renew certificates that are due for renewal.
```bash
sudo certbot renew
```

## List Certificates
Show certificate names, paths, and expiration dates.
```bash
sudo certbot certificates
```

## Logs
Inspect renewal errors and service history.
```bash
sudo tail -n 50 /var/log/letsencrypt/letsencrypt.log
sudo journalctl -u certbot.service -n 50
```

## Certificate Files
- Certificate: `/etc/letsencrypt/live/example.com/fullchain.pem`
- Private key: `/etc/letsencrypt/live/example.com/privkey.pem`

## Troubleshooting
- **404:** Check Nginx virtual hosts and ACME challenge routing.
- **Timeout:** Check DNS, firewall, NAT, and public port 80 connectivity.
- **Wildcard:** Use DNS-01 with a DNS API plugin for automatic renewal.

Keep port 80 accessible for HTTP-01 renewal. The Nginx plugin reloads Nginx after successful renewal. No additional cron job is needed when the timer is active.
