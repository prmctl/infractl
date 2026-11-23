
```sh
/system reset-configuration no-defaults=no skip-backup=yes
/ip dns set servers=8.8.8.8,1.1.1.1 allow-remote-requests=yes
/ip address add address=212.33.202.174/24 interface=ether1
/ip route add dst-address=0.0.0.0/0 gateway=212.33.202.1
```