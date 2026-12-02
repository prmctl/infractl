
```py
sudo python3 - <<'PY'
import json
import secrets

path = "/opt/centrifugo/config.json"

with open(path) as f:
    config = json.load(f)

config["client"]["token"]["hmac_secret_key"] = secrets.token_hex(32)

config["client"]["allowed_origins"] = [
    "https://subfan.org",
    "https://www.subfan.org",
    "https://pusher.subfan.org"
]

config["http_api"]["key"] = secrets.token_hex(32)

config["admin"]["enabled"] = True
config["admin"]["password"] = secrets.token_hex(16)
config["admin"]["secret"] = secrets.token_hex(32)

config["channel"] = {
    "namespaces": [
        {
            "name": "public",
            "allow_subscribe_for_client": True
        },
        {
            "name": "private",
            "allow_user_limited_channels": True
        },
        {
            "name": "notifications",
            "allow_user_limited_channels": True,
            "history_size": 100,
            "history_ttl": "300s",
            "force_recovery": True
        },
        {
            "name": "chat",
            "allow_user_limited_channels": True,
            "presence": True,
            "history_size": 100,
            "history_ttl": "300s",
            "force_recovery": True
        }
    ]
}

with open(path, "w") as f:
    json.dump(config, f, indent=2)
    f.write("\n")

print("Configuration updated successfully.")
PY
```
