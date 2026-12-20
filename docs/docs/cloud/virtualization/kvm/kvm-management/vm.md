
# VM Creation

## Check Current State
```sh
sudo virt-host-validate qemu
```
```sh
sudo virsh -c qemu:///system version
```
```sh
sudo virsh nodeinfo
```
```sh
sudo virsh list --all
```
```sh
sudo virsh net-list --all
```
```sh
sudo virsh pool-list --all
```
```sh
free -h
```
```sh
df -h
```
```sh
ip -br addr
```

## Define VM Variables
```sh
VM_NAME="prod-app01"
VM_CPU=4
VM_RAM=8192
VM_DISK_SIZE="50G"
```
```sh
VM_STORAGE="/var/lib/libvirt/images"
VM_DISK="${VM_STORAGE}/${VM_NAME}.qcow2"
```
```sh
VM_ISO="/opt/os/debian-13.8.0-amd64-netinst.iso"
```
```sh
VM_NETWORK="prod-network"
VM_OS_VARIANT="debian12"
```

## Pre-Provisioning Checks

check vm name confilict
```sh
sudo virsh dominfo "$VM_NAME"
```

check storage
```sh
sudo ls -ld "$VM_STORAGE"

df -h "$VM_STORAGE"
```

check iso file
```sh
ls -lh "$VM_ISO"

sha256sum "$VM_ISO"
```

check network
```sh
sudo virsh net-info "$VM_NETWORK"

sudo virsh net-dumpxml "$VM_NETWORK"
```


check existed OS Variants
```sh
virt-install --osinfo list
```

## Create Virtual Disk
```sh
sudo qemu-img create -f qcow2 "$VM_DISK"  "$VM_DISK_SIZE"
```


## Create VM
```sh
sudo virt-install \
    --connect qemu:///system \
    --name "$VM_NAME" \
    --virt-type kvm \
    --memory "$VM_RAM" \
    --vcpus "$VM_CPU" \
    --cpu host-model \
    --os-variant "$VM_OS_VARIANT" \
    --disk path="$VM_DISK",format=qcow2,bus=virtio \
    --cdrom "$VM_ISO" \
    --network network="$VM_NETWORK",model=virtio \
    --graphics none \
    --console pty,target_type=serial \
    --boot hd \
    --noautoconsole
```

##  Verify Virtual Machine
```sh
sudo virsh list --all
```
```sh
sudo virsh list --all
```
```sh
sudo virsh dominfo "$VM_NAME"
```
```sh
sudo virsh domblklist "$VM_NAME"
```
```sh
sudo virsh domiflist "$VM_NAME"
```
```sh
sudo virsh vcpuinfo "$VM_NAME"
```
```sh
sudo virsh dommemstat "$VM_NAME"
```


## Connect To VM Consol
```sh
sudo virsh console "$VM_NAME"
```


## Remove Installation Media

check successfull installation
```sh
sudo virsh domstate "$VM_NAME"

sudo virsh domblklist "$VM_NAME" --details
```

```sh
sudo virsh change-media "$VM_NAME" hda --eject --config
```

check boot order
```sh
sudo virsh dumpxml "$VM_NAME"
```

## Start VM 
```sh
sudo virsh start "$VM_NAME"
```
```sh
sudo virsh console "$VM_NAME"
```


##  Configure Autostart

set auto start
```sh
sudo virsh autostart "$VM_NAME"
```

disable autostart
```sh
sudo virsh autostart "$VM_NAME" --disable
```


## Backup VM Configuration

```sh
mkdir -p ~/vm-config-backups

sudo virsh dumpxml "$VM_NAME" --inactive > ~/vm-config-backups/"${VM_NAME}.xml"
```


## Rollback Procedure

shutdown vm
```sh
sudo virsh shutdown "$VM_NAME"
```
check vm status
```sh
sudo virsh domstate "$VM_NAME"
```

remove
```sh
sudo virsh undefine "$VM_NAME"
```