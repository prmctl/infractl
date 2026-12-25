


# Storage Management Commands

## Management Commands
__List all storage pools:__
```bash
virsh pool-list --all
```

__Display information about the default storage pool:__
```bash
virsh pool-info default
```

__List storage volumes in the default pool:__
```bash
virsh vol-list default
```

__List disks attached to a virtual machine:__
```bash
virsh domblklist ubuntu-vm01
```

__Check available disk space on the host:__
```bash
df -h
```

__List block devices:__
```bash
lsblk
```

__Inspecting Disk Image Information__
Preferably, run this command while the virtual machine is powered off:
```bash
qemu-img info /var/lib/libvirt/images/ubuntu-vm01.qcow2
```





## Creating a Storage Pool and Virtual Disk

__Creating the Storage Directory__
```bash
sudo mkdir -p /var/lib/vm-storage
```

__Defining the Storage Pool__

```bash
virsh pool-define-as \
  --name vm-storage \
  --type dir \
  --target /var/lib/vm-storage
```

__Activating the Storage Pool__

```bash
virsh pool-start vm-storage
```

Enable automatic startup when the host boots:
```bash
virsh pool-autostart vm-storage
```

Verify the storage pool status:
```bash
virsh pool-list --all
```

__Creating a Virtual Disk__

Create a virtual disk with a capacity of 50 GB.

```bash
virsh vol-create-as \
  --pool vm-storage \
  --name data01.qcow2 \
  --capacity 50G \
  --format qcow2
```

| Parameter    | Description          |
|--------------|----------------------|
| `--pool`     | Storage pool name    |
| `--name`     | Disk image filename  |
| `--capacity` | Virtual disk capacity|
| `--format`   | Disk image format    |

__Verifying the Created Virtual Disk__

```bash
virsh vol-list vm-storage
```

Example output:
```plaintext
Name          Path
------------------------------------------
data01.qcow2  /var/lib/vm-storage/data01.qcow2
```

Display virtual disk information:
```bash
virsh vol-info data01.qcow2 --pool vm-storage
```

__Alternative Method for Creating a Virtual Disk__
A virtual disk can also be created directly without using
the storage pool management commands.
```bash
sudo qemu-img create -f qcow2 /var/lib/vm-storage/data02.qcow2 50G
```

Refresh the storage pool to update its volume list:
```bash
virsh pool-refresh vm-storage
```

__Attaching the Virtual Disk to a Virtual Machine__
Assume that the virtual machine is running and the
target device name `vdb` is available.

```bash
virsh attach-disk ubuntu-vm01 \
  /var/lib/vm-storage/data01.qcow2 \
  vdb \
  --driver qemu \
  --subdriver qcow2 \
  --targetbus virtio \
  --live --config
```





