
# Installation



installation validation
```sh
egrep -c '(vmx|svm)' /proc/cpuinfo
```

**vmx** : Intel
**svm** : AMD




install kvm
```sh
sudo apt install -y qemu-kvm libvirt-daemon-system libvirt-clients virtinst
```
**qemu-kvm** : 
**libvirt-daemon-system** : 
**libvirt-clients** :
**virtinst** :


```sh
systemctl status libvirtd
```

```sh
sudo systemctl enable --now libvirtd
```

check socket status
```sh
systemctl status virtqemud.socket
```

validate installation
```sh
sudo virt-host-validate qemu
```

check service connection
```sh
virsh -c qemu:///system list --all
```

check default network
```sh
virsh -c qemu:///system net-list --all
```


# Vm 

## VM Creation

iso path

```sh
/var/lib/libvirt/images/ubuntu.iso
```

crate a new vm

```sh
sudo virt-install \
  --connect qemu:///system \
  --name ubuntu-vm01 \
  --vcpus 2 \
  --memory 4096 \
  --disk size=30,format=qcow2,bus=virtio \
  --cdrom /var/lib/libvirt/images/ubuntu.iso \
  --os-variant ubuntu24.04 \
  --network network=default,model=virtio \
  --graphics vnc,listen=127.0.0.1 \
  --noautoconsole
```

### OS Installation


step 1. find vm consol port

```sh
virsh vncdisplay ubuntu-vm01
```

step 2. SSH Tunnel from desktop to host

```sh
ssh -N -L 5900:127.0.0.1:5900 user@HOSTIP
```
step 3. connect to graphical consol
with
- RealVNC Viewer
- TigerVNC
- Remmina

and 
- IP : 127.0.0.1
- Port: 5900 or ...


## VM Life cycle
list of started vms
```sh
virsh list
```
list of all vms (start/shutdown/suspend)
```sh
virsh list --all
```
start a VM
```sh
virsh start ubuntu-vm01
```
shutdown(stop all services and store all data)
```sh
virsh shutdown ubuntu-vm01
```
destroy VM
```sh
virsh destroy ubuntu-vm01
```
reboot vm
```sh
virsh reboot ubuntu-vm01
```
suspend vm(stop process - allocated ram)
```sh
virsh suspend ubuntu-vm01
```
revert suspend
```sh
virsh resume ubuntu-vm01
```
set autostart VM
```sh
virsh autostart ubuntu-vm01
```
disable autostart
```sh
virsh autostart ubuntu-vm01 --disable
```

remove a vm (without remove disk)
```sh
virsh undefine ubuntu-vm01
```
```sh
virsh undefine ubuntu-vm01 --remove-all-storage
```

## VMs Status

vms list
```sh
virsh list --all
```

vm Info
```sh
virsh dominfo ubuntu-vm01
```

vm consol address
```sh
virsh vncdisplay ubuntu-vm01
```


## Update VM Config

config path
```sh
/etc/libvirt/qemu/
```

view vm config
```sh
virsh dumpxml ubuntu-vm01
```

edit vm config
```sh
virsh edit ubuntu-vm01
```

### Change VM Config

step 1. shutdown VM
```sh
virsh shutdown ubuntu-vm01
```

set maximum cpu 
```sh
virsh setvcpus ubuntu-vm01 4 --maximum --config
```

set  cpu 
```sh
virsh setvcpus ubuntu-vm01 4 --config
```
set maximum memory 
```sh
virsh setmaxmem ubuntu-vm01 8G --config
```

set memory
```sh
virsh setmem ubuntu-vm01 8G --config
```


### Backup VM Config

backup vm config
```sh
virsh dumpxml --inactive ubuntu-vm01 > backup.xml
```

restore vm config
```sh
virsh define backup.xml
```

# Network


## VM Network Connection
we have several methods for connect vms to virtual networks
the diffrence between the methods is :
- vm & host connections
- vm & physical network
- vm & Internet
- vm & vm

### NAT
In this method, virtual machines are placed on a private network, and the host acts as a router and performs Network Address Translation (NAT).
```sh
                  [ Internet ]
                       |
                  [ Router ]
                  192.168.1.1
                       |
+----------------------|----------------------+
| KVM Host             |                      |
|                    eth0                     |
|                192.168.1.10                 |
|                      |                      |
|              [ NAT / Routing ]              |
|                      |                      |
|              +---------------+              |
|              |    virbr0     |              |
|              | 192.168.122.1 |              |
|              +---------------+              |
|                 |         |                 |
|               vnet0     vnet1               |
|                 |         |                 |
|              +-----+   +-----+              |
|              | VM1 |   | VM2 |              |
|              +-----+   +-----+              |
|                 |         |                 |
|       192.168.122.10   192.168.122.20       |
+---------------------------------------------+
```
Linux Components Used
- Linux Bridge
- TAP Interface
- IP Forwarding
- Netfilter
- Masquerade
- dnsmasq
- Conntrack


How It Works
Suppose a virtual machine wants to connect to the Internet.
Packet addresses before leaving the host:

```sh
Source:      192.168.122.10
Destination: 8.8.8.8
```
Packet addresses after passing through the host:
```sh
Source:      192.168.1.10
Destination: 8.8.8.8
```
The host modifies the source address and, upon receiving a response, forwards it to the corresponding virtual machine.
Port forwarding can be used to allow inbound access from an external network.

**Connectivity Status**

| Connection                                  | Status                   |
| ------------------------------------------- | ------------------------ |
| Virtual machine to Internet                 | Supported                |
| Virtual machine to host                     | Supported                |
| Host to virtual machine                     | Supported                |
| Virtual machine to virtual machine          | Supported                |
| Virtual machine to physical network         | Supported                |
| Physical network to virtual machine (inbound) | Not supported by default |


**Advantages:** Easy setup, no need to modify the physical router, suitable for lab environments and outbound Internet access.

**Disadvantages:** Limited inbound connectivity, potential need for port forwarding, and additional processing overhead for Network Address Translation (NAT).

**Use Cases:** Lab environments, software development virtual machines, and virtual machines that do not require direct access from the physical network.

#### In KVM
default network type in kvm is this method

config sample
```xml
<network>
  <name>nat-net</name>
  <forward mode='nat'/>
  <bridge name='virbr10'/>
  <ip address='192.168.122.1' prefix='24'>
    <dhcp>
      <range start='192.168.122.10'
             end='192.168.122.200'/>
    </dhcp>
  </ip>
</network>
```



### Bridge
In this method, a software switch is created in Linux, to which the physical network interface and the virtual machines' network interfaces are connected.
From the network's perspective, each virtual machine behaves like an independent computer.


```sh
                    [ Internet ]
                         |
                     [ Router ]
                     192.168.1.1
                         |
                [ Physical Switch ]
                         |
+------------------------|------------------------+
| KVM Host               |                        |
|                      eth0                       |
|                        |                        |
|          +-------------+-------------+          |
|          |        Linux Bridge       |          |
|          |            br0            |          |
|          |       192.168.1.10        |          |
|          +-------------+-------------+          |
|                  |           |                  |
|                vnet0       vnet1                |
|                  |           |                  |
|               +-----+     +-----+               |
|               | VM1 |     | VM2 |               |
|               +-----+     +-----+               |
|                  |           |                  |
|           192.168.1.20  192.168.1.30            |
+-------------------------------------------------+
```




### Isolated
```sh
                    [ Internet ]
                         |
                     [ Router ]
                         |
+------------------------|------------------------+
| KVM Host             eth0                       |
|                   192.168.1.10                  |
|                        |                        |
|                        X                        |
|                   No Forwarding                 |
|                        X                        |
|                        |                        |
|              +----------------+                 |
|              |     virbr1     |                 |
|              |  10.10.10.1    |                 |
|              +----------------+                 |
|                  |         |                    |
|                vnet0     vnet1                  |
|                  |         |                    |
|               +-----+   +-----+                 |
|               | VM1 |   | VM2 |                 |
|               +-----+   +-----+                 |
|                  |         |                    |
|             10.10.10.10  10.10.10.20            |
+-------------------------------------------------+
```

### Routed

In this method, virtual machines are placed on a separate subnet, and the host acts as a router without performing Network Address Translation (NAT).

```sh
                    [ Internet ]
                         |
                     [ Router ]
                     192.168.1.1
                         |
            Route: 10.20.0.0/24
            Via:   192.168.1.10
                         |
+------------------------|------------------------+
| KVM Host               |                        |
|                      eth0                       |
|                   192.168.1.10                  |
|                        |                        |
|               +----------------+                |
|               |   IP Routing   |                |
|               |     No NAT     |                |
|               +----------------+                |
|                        |                        |
|               +----------------+                |
|               |     virbr2     |                |
|               |   10.20.0.1    |                |
|               +----------------+                |
|                   |         |                   |
|                 vnet0     vnet1                 |
|                   |         |                   |
|                +-----+   +-----+                |
|                | VM1 |   | VM2 |                |
|                +-----+   +-----+                |
|                   |         |                   |
|              10.20.0.10  10.20.0.20             |
+-------------------------------------------------+
```




### Macvtap

This method allows a virtual machine to connect to the host's network interface without creating a traditional Linux bridge.
The technology used is a combination of two Linux networking features:
‍‍‍
```sh
MACVLAN + TAP = MACVTAP
```

```sh
                    [ Internet ]
                         |
                     [ Router ]
                     192.168.1.1
                         |
                [ Physical Switch ]
                         |
+------------------------|------------------------+
| KVM Host               |                        |
|                      eth0                       |
|                   192.168.1.10                  |
|                        |                        |
|              +---------+---------+              |
|              |                   |              |
|          macvtap0            macvtap1           |
|              |                   |              |
|           +-----+             +-----+           |
|           | VM1 |             | VM2 |           |
|           +-----+             +-----+           |
|              |                   |              |
|       192.168.1.20        192.168.1.30          |
|                                                 |
|             No Linux Bridge Device              |
+-------------------------------------------------+
```

How It Works : Each virtual machine has its own independent MAC address and connects to the host's physical network interface through a macvtap interface.
Virtual machines are typically on the same physical subnet as the host.
```sh
eth0
  |
  +-- Host MAC
  |
  +-- macvtap0 --> VM1 MAC
  |
  +-- macvtap1 --> VM2 MAC
```

Important Limitation of Macvtap : A virtual machine typically cannot communicate directly with the host through the parent physical network interface.

```sh
VM1  <----------> LAN       OK
VM1  <----------> Internet  OK
VM1  <----X-----> Host      FAIL
```

To overcome this limitation, a second virtual network interface can be added to the virtual machine and connected to an internal network.
```sh
+----------------------------------------+
| KVM Host                               |
|                                        |
| eth0 ---------------------> LAN        |
|   |                                    |
| macvtap0                               |
|   |                                    |
|   |   +-------------------------+      |
|   +---| NIC1                    |      |
|       |          VM1            |      |
|   +---| NIC2                    |      |
|   |   +-------------------------+      |
|   |                                    |
| virbr1                                 |
|   |                                    |
| Host Internal IP                       |
+----------------------------------------+
```

### Compair Networks
```sh
NAT
===============================
[ VM ] -- [ Bridge ] -- [ NAT ] -- [ LAN ]

Bridge
===============================
[ VM ] -- [ Bridge ] -- [ NIC ] -- [ LAN ]

Isolated
===============================
[ VM ] -- [ Bridge ] -- X -- [ LAN ]

Routed
===============================
[ VM ] -- [ Bridge ] -- [ Routing ] -- [ LAN ]


Macvtap
===============================
[ VM ] -- [ Macvtap ] -- [ NIC ] -- [ LAN ]
```



### In Libvirt

```sh
NAT      = Bridge + Routing + NAT
Bridge   = Bridge + Physical NIC
Isolated = Bridge + No External Forwarding
Routed   = Bridge + Routing
Macvtap  = MACVTAP + Physical NIC
```


## Network Commands

show all vrtual networks
```sh
virsh net-list --all
```

show default network config
```sh
virsh net-dumpxml default
```
show vm intefaces
```sh
virsh domiflist ubuntu-vm01
```

## New Vitual Network

### Create Vitual Network
```sh
vim my-network.xml
```
```xml
<network>
  <name>my-network</name>
  <forward mode='nat'/>
  <bridge name='virbr10'/>
  <ip address='10.10.10.1'
      netmask='255.255.255.0'>
    <dhcp>
      <range start='10.10.10.100'
             end='10.10.10.200'/>
    </dhcp>
  </ip>
</network>
```

register network
```sh
virsh net-define my-network.xml
```

network activation
```sh
virsh net-start my-network
```

autostart netwotk
```sh
virsh net-autostart lab-network
```
check network connections
```sh
virsh net-list --all
```
check virtual switch
```sh
ip addr show virbr10
```

### connect a vm to a network
```sh
virsh attach-interface \
  --domain ubuntu-vm01 \
  --type network \
  --source my-network \
  --model virtio \
  --live \
  --config
```

check vm interfaces
```sh
virsh domiflist ubuntu-vm01
```

```sh
virsh net-update my-network \
  add-last ip-dhcp-host \
  "<host mac='52:54:00:12:34:56' \
  name='ubuntu-vm01' \
  ip='10.10.10.50'/>" \
  --live --config
```


# Storage
# Snappshot

# Optimization
## CPU Optimization
## RAM Optimization
## Storage Optimization
## Network Optimization
# Host & Guest Security
# Monitoring
# TSHOOT
# Automation

## Cloud init

### Step 1 . Download OS Image 

```sh
cd /tmp
```
```sh
wget https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
```

### Step 2 . VM Disk Creation
```sh
sudo qemu-img convert -O qcow2 noble-server-cloudimg-amd64.img /var/lib/libvirt/images/cloud-vm01.qcow2
```
resize to 30GB
```sh
sudo qemu-img resize /var/lib/libvirt/images/cloud-vm01.qcow2 30G
```

### Stpe 3 . Create Config File
```sh
vim user-data
```

file content
```yml
#cloud-config

hostname: cloud-vm01

users:
  - name: admin
    groups: sudo
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - ssh-ed25519 YOUR_PUBLIC_KEY

ssh_pwauth: false

package_update: true

packages:
  - nginx
  - qemu-guest-agent

runcmd:
  - systemctl enable --now nginx
  - systemctl start qemu-guest-agent

```

### Step 4 . VM Config file

```sh
vim meta-data
```
file content
```yml
instance-id: cloud-vm01
local-hostname: cloud-vm01
```

### Step 5. Disk Config
tool installation
```sh
sudo apt install -y cloud-image-utils
```

create config disk
```sh
sudo cloud-localds /var/lib/libvirt/images/cloud-vm01-seed.iso user-data meta-data
```

### Step 6. Create a VM
```sh
sudo virt-install \
  --connect qemu:///system \
  --name cloud-vm01 \
  --memory 4096 \
  --vcpus 2 \
  --disk path=/var/lib/libvirt/images/cloud-vm01.qcow2,bus=virtio \
  --disk path=/var/lib/libvirt/images/cloud-vm01-seed.iso,device=cdrom \
  --os-variant ubuntu24.04 \
  --network network=default,model=virtio \
  --import \
  --graphics none \
  --noautoconsole
```

### Stpe 7. check result
on thr host
```sh
virsh domifaddr cloud-vm01
```
check report on the vm
```sh
cloud-init status --wait
```


## VM Template

A VM that installed os , package and init configs and ready to duplicate

### step 1. install tool
```sh
sudo apt install -y virtinst libguestfs-tools
```

### Step 2. template VM
Shutdown VM
```sh
virsh shutdown ubuntu-vm01
```

Check status
```sh
virsh domstate ubuntu-vm01
```

Replicate VM
```sh
sudo virt-clone --connect qemu:///system --original ubuntu-vm01 --name ubuntu-vm02 --auto-clone
```

### Step 3. Remove Repeted  
```sh
virt-sysprep
```

```sh
sudo virt-sysprep -d ubuntu-vm02 --operations machine-id,ssh-hostkeys
```

### Stpe 4. Rename

```sh
sudo virt-sysprep -d ubuntu-vm02 --hostname ubuntu-vm02
```

### Stpe 5. Create a Disk
```sh
sudo qemu-img convert -O qcow2 /var/lib/libvirt/images/ubuntu-vm01.qcow2 /var/lib/libvirt/images/template.qcow2
```

```sh
sudo virt-sysprep -a /var/lib/libvirt/images/template.qcow2 --operations machine-id,ssh-hostkeys
```

### Step 6. Create depend disk

```sh
sudo qemu-img create -f qcow2 -F qcow2 -b /var/lib/libvirt/images/template.qcow2 /var/lib/libvirt/images/linked-vm01.qcow2
```


### Step 7. Create a VM from depended disk
```sh
sudo virt-install \
  --connect qemu:///system \
  --name linked-vm01 \
  --memory 4096 \
  --vcpus 2 \
  --disk path=/var/lib/libvirt/images/linked-vm01.qcow2,bus=virtio \
  --network network=default,model=virtio \
  --os-variant ubuntu24.04 \
  --import \
  --graphics none \
  --noautoconsole
```

### Step 8. Check Result
```sh
virsh list --all
```
Check Disk Dependency (in shutdown mode)
```sh
sudo qemu-img info --backing-chain /var/lib/libvirt/images/linked-vm01.qcow2
```
