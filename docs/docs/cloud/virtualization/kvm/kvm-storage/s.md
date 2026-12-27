


# Storage Pool


show storage pools
```sh
virsh -c qemu:///system pool-list --all --details
```



show a storage pool info 
```sh
virsh -c qemu:///system pool-dumpxml base
```


show storage items in a pool
```sh
virsh -c qemu:///system vol-list base --details
```


pools info path 
```sh
cd /etc/libvirt/storage/
```

## Create a new pool
create a path
```sh 
mkdir /var/lib/libvirt/pool_name
```

check status
```sh
virsh -c qemu:///system pool-define-as pool_name dir \
  --target /var/lib/libvirt/pool_name \
  --print-xml
```

create pool
```sh
virsh -c qemu:///system pool-define-as pool_name dir \
  --target /var/lib/libvirt/pool_name
```

activate pool
```sh
virsh -c qemu:///system pool-start pool_name
```

auto activation after reboot host
```sh
virsh -c qemu:///system pool-autostart pool_name
```


## Create Virtual Disk

RAW Format
```sh
virsh -c qemu:///system vol-create-as pool_name \
  test-raw.raw 1G \
  --format raw \
  --allocation 0
```
QCOW2 Format
```sh
virsh -c qemu:///system vol-create-as pool_name \
  kvmlab-test01.qcow2 5G \
  --format qcow2 \
  --allocation 0
```