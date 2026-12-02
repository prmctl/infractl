

init config
```sh
server {
    listen 80;
    server_name stage.subfan.org;

    location / {
        return 301 https://$host$request_uri;
    }
}

```

get ssl
```sh
sudo nginx -t && sudo systemctl reload nginx
sudo certbot certonly --nginx -d example.com --email mail@gmail.com --agree-tos --no-eff-email
```

final config
```sh
server {
    listen 80;
    server_name stage.subfan.org;

    location / {
        return 301 https://$host$request_uri;
    }
}

server {
    listen 443 ssl;
    server_name example.com;

    ssl_certificate /etc/letsencrypt/live/example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;

    include /etc/letsencrypt/options-ssl-nginx.conf;
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;

    client_max_body_size 128M;

    location / {
        proxy_pass http://192.168.1.29:6023;

        proxy_http_version 1.1;

        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Port 443;

        proxy_read_timeout 300;
        proxy_connect_timeout 300;
        proxy_send_timeout 300;
    }
}
```


