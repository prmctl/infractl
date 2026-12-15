


‍‍‍login to registery
```sh
docker login registry.example.com
```

if have a specific port 

```sh
docker login registry.example.com:5000
```

```sh
echo "$REGISTRY_PASSWORD" | docker login registry.example.com -u "$REGISTRY_USERNAME" --password-stdin
```


Accept insecure registery

change config
```sh
sudo vim /etc/docker/daemon.json
```
```json
{
  "insecure-registries": ["registry.example.com:5000"]
}
```
restart config
```sh
sudo systemctl restart docker
```

login
```sh
docker login registry.example.com:5000
```
