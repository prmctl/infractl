

# Installation
```sh
curl -sL https://containerlab.dev/setup | sudo -E bash -s "all"
```

# Commands

Run Lab
```sh
sudo containerlab deploy -t topology.clab.yml
```

Delete Lab
```sh
sudo containerlab destroy -t topology.clab.yml
```

Devices Status
```sh
sudo containerlab inspect -t topology.clab.yml
```

Device Terminal
```sh
sudo docker exec -it clab-mynetwork-pc1 sh
```

Show Graphical View
```sh
sudo containerlab graph -t topology.clab.yml
```



# Lab Design 


```yml
name: mynetwork

topology:
  defaults:
    kind: linux
    image: alpine:latest

  nodes:
    pc1:
      exec:
        - ip addr add 192.168.10.10/24 dev eth1
        - ip link set eth1 up
        - ip route add 192.168.20.0/24 via 192.168.10.1

    r1:
      exec:
        - ip addr add 192.168.10.1/24 dev eth1
        - ip addr add 192.168.20.1/24 dev eth2
        - ip link set eth1 up
        - ip link set eth2 up
        - sysctl -w net.ipv4.ip_forward=1

    pc2:
      exec:
        - ip addr add 192.168.20.10/24 dev eth1
        - ip link set eth1 up
        - ip route add 192.168.10.0/24 via 192.168.20.1

  links:
    - endpoints: ["pc1:eth1", "r1:eth1"]
    - endpoints: ["r1:eth2", "pc2:eth1"]


```