

# Connection Log

server side
```sh
sudo journalctl -u openvpn-server@server -f -n 100
```


client side
```sh
sudo journalctl -u 'openvpn*' -f -n 100
```