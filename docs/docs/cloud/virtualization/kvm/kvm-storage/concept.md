
# Storage Concepts
The virtual machine sees its disk as a physical disk; however, on the host side, this disk can be either a file or a block device.








## Disc Format
__RAW__
A simple disk image format with a straightforward structure and low overhead.
```sh
ubuntu-vm01.raw
```
__QCOW2__
An advanced disk image format that supports dynamic allocation, internal snapshots, and compression.
```sh
ubuntu-vm01.qcow2
```
 
| Feature              | RAW               | QCOW2     |
|----------------------|-------------------|-----------|
| Processing overhead  | Lower             | Higher    |
| Dynamic allocation   | Via sparse files  | Supported |
| Internal snapshots   | Not supported     | Supported |
| Internal compression | Not supported     | Supported |
| Structural complexity| Low               | Higher    |



### Disk Space Allocation

__Thin Provisioning__
Physical storage space is allocated dynamically as data blocks are written.

__Thick Provisioning__
The required disk space is fully reserved upfront.

### Storage Pool
A storage location used to store and manage virtual machine disks.

__Types of Storage Pools__
| Type        | Use Case                              |
|-------------|---------------------------------------|
| `Directory` | Disk storage in a directory           |
| `LVM`       | Storage on logical volumes            |
| `NFS`       | Network-based file storage            |
| `iSCSI`     | Network-based block storage           |
| `Ceph RBD`  | Distributed block storage             |
| `ZFS`       | Storage with advanced features        |

These storage pool types are supported by the libvirt
virtualization management service.

### Storage Volume
A disk image file or block device located within a storage pool.



