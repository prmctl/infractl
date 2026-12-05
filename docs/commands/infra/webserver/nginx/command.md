

# Hands On Commands
find config file for a IP
```sh
grep -rnF '192.168.1.2' /etc/nginx/
sudo nginx -T 2>/dev/null | grep -nE -C 10 '192\.168\.1\.2([^0-9.]|$)'
```