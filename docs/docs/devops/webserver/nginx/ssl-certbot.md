


```sh
server {
    listen 192.168.1.3:80;
    server_name example.com;

    access_log /var/log/nginx/example.access.log;
    error_log /var/log/nginx/example.error.log;

    location / {
        proxy_pass http://192.168.1.4:PORT;

        proxy_http_version 1.1;

        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;

        proxy_connect_timeout 60s;
        proxy_send_timeout 60s;
        proxy_read_timeout 60s;
    }
}
```

```sh
sudo ln -sfn /etc/nginx/sites-available/example.com /etc/nginx/sites-enabled/example.com
```
```sh
sudo nginx -t
```

```sh
sudo systemctl reload nginx
```



```sh
sudo mkdir -p /var/www/certbot/.well-known/acme-challenge
```

```sh
sudo chmod -R 755 /var/www/certbot
```
```sh
sudo certbot --nginx -d example.com --redirect
```



Renew
```sh
sudo systemctl enable --now certbot.timer
sudo systemctl status certbot.timer
sudo systemctl list-timers --all | grep certbot
sudo certbot renew --dry-run
```

```sh
sudo certbot run --authenticator webroot --installer nginx --webroot-path /var/www/certbot -d example.com --redirect
```