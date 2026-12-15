
# Docker Config 

PATH

```sh
/etc/docker/daemon.json 
```

```sh
sudo docker info --format '{{json .ServerVersion}}'
```

Json Version

```sh
sudo docker info --format '{{json .ServerVersion}}'
```
formated version
```sh
sudo docker info --format '{{json .}}' | jq .
```

# Docker Config Sample
```json
{
  "live-restore": true,
  "log-driver": "local",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3",
    "compress": "true"
  },
  "no-new-privileges": true,
  "insecure-registries": [
    "192.168.1.8:8080",
    "192.168.1.8:8443"
  ],
  "registry-mirrors": [
    "https://192.168.1.8:8443"
  ]
}

```