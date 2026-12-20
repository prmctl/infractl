

check virtual networks
```sh
sudo virsh -c qemu:///system net-list --all
```


check virtual vms
```sh
sudo virsh -c qemu:///system list --all
```

check storage pools
```sh
sudo virsh -c qemu:///system pool-list --all
```


check host info by Libvirt
```sh
sudo virsh -c qemu:///system nodeinfo
```



