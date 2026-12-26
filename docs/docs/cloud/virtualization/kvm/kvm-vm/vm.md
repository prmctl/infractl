
‍‍‍‍‍ 

vms list
```sh
sudo virsh -r -c qemu:///system list --all
```

vm information

```sh
sudo virsh -r -c qemu:///system dominfo VM_NAME
```

???
```sh
sudo virt-host-validate qemu
```


show live config of vm (current config)
```sh
sudo virsh -r -c qemu:///system dumpxml VM_NAME
```

Persistent config (load after reboot)
```sh
sudo virsh -r -c qemu:///system dumpxml --inactive VM_NAME
```

access to a vm with kvm consol
```sh
sudo virsh -c qemu:///system console kvmlab-alpine-base
```


# Vm Creation

## Create Virtual Disk File

## Define Virtual Hard Ware

## Attach OS File

## Start VM

## Os Installation

## Config Network