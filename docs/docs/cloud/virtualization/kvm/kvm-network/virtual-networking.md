# KVM Virtual Networking

## 1. Networking Architecture

KVM provides hardware-assisted virtualization.

QEMU provides virtual network devices and connects
them to host-side networking backends.

Libvirt manages virtual machine interfaces and
virtual network configurations.

Linux provides the underlying networking infrastructure.

```text
          Virtual Machine
                 |
           Virtual NIC
                 |
                QEMU
                 |
        Host Network Backend
                 |
       Linux Networking Stack
                 |
          Physical Network
```

### Component Responsibilities

| Component | Responsibility |
| --- | --- |
| KVM | Hardware-assisted virtualization |
| QEMU | Virtual network devices and backends |
| VirtIO | Paravirtualized network interface |
| Libvirt | Virtual network management |
| Linux Bridge | Layer 2 switching |
| TAP | VM-to-host Ethernet connectivity |
| Macvtap | Direct network attachment |
| Netfilter | Packet filtering and NAT |
| Conntrack | Connection tracking |
| dnsmasq | DHCP and DNS services |

---

## 2. Linux Bridge and TAP Interfaces

A Linux bridge acts as a software Ethernet switch.

A TAP interface connects a virtual machine's
network backend to the host networking stack.

Libvirt commonly names VM TAP interfaces vnet0,
vnet1, vnet2, and so on.

```text
          Debian Host
               |
         Linux Bridge
       +-------+-------+
       |               |
     vnet0           vnet1
       |               |
      QEMU            QEMU
       |               |
   VirtIO NIC      VirtIO NIC
       |               |
      eth0            eth0
       |               |
      VM1             VM2
```

### Characteristics

- A bridge forwards Ethernet frames.
- TAP interfaces carry Ethernet frames.
- A bridge does not require an IP address for switching.
- Assigning an IP to a bridge connects the host's
  Layer 3 stack to that network.
- TAP interface names are assigned dynamically
  unless explicitly configured.

### Inspection Commands

```sh
ip link show
```
```sh
ip address show
```
```sh
bridge link show
```
```sh
bridge fdb show
```

---

## 3. Libvirt Virtual Networks

A Libvirt network is a managed network definition.

Depending on its configuration, Libvirt can manage:

- Linux bridges.
- IP addressing.
- IP forwarding.
- Firewall rules.
- NAT rules.
- DHCP services.
- DNS services.

```text
Libvirt Network
|
+-- Network Name
+-- Forwarding Mode
+-- Bridge Configuration
+-- IP Configuration
+-- DHCP
+-- DNS
+-- Firewall / NAT
```

A Libvirt network and a Linux bridge are not
the same object.

```text
Libvirt Network Name : default
Linux Bridge Name    : virbr0
```

Libvirt can also reference an externally managed
bridge without creating or configuring it.

---

## 4. NAT Networking

### Implementation

Libvirt creates an internal bridge and configures
the host to provide routed and NAT-based connectivity.

```text
                Internet
                    |
                DC Router
                    |
                  eno1
              203.0.113.10
                    |
          +-------------------+
          |    Debian Host    |
          | Routing + NAT     |
          +-------------------+
                    |
              192.168.122.1
                    |
                 virbr0
              |          |
            vnet0      vnet1
              |          |
             VM1        VM2
             .10        .20
```

### Addressing

```text
Host Uplink : 203.0.113.10/24
DC Gateway  : 203.0.113.1

Bridge      : virbr0
Bridge IP   : 192.168.122.1/24

VM1         : 192.168.122.10/24
VM2         : 192.168.122.20/24
VM Gateway  : 192.168.122.1
```

### Host Responsibilities

- Layer 2 switching.
- IP forwarding.
- Source NAT.
- Connection tracking.
- Firewall management.
- DHCP and DNS when configured.

The physical interface is not a member of virbr0.

### Packet Flow

```text
VM
 |
TAP
 |
virbr0
 |
Host IP Routing
 |
Netfilter NAT
 |
eno1
 |
External Network
```

### Libvirt Network XML

File: nat-net.xml

```xml
<network>
  <name>nat-net</name>
  <forward mode='nat'/>
  <bridge name='virbr10' stp='on' delay='0'/>
  <ip address='192.168.10.1' netmask='255.255.255.0'>
    <dhcp>
      <range start='192.168.10.100' end='192.168.10.200'/>
    </dhcp>
  </ip>
</network>
```

### Create the Network

```sh
virsh net-define nat-net.xml
```
```sh
virsh net-start nat-net
```
```sh
virsh net-autostart nat-net
```

### VM Interface XML

```xml
<interface type='network'>
  <source network='nat-net'/>
  <model type='virtio'/>
</interface>
```

### Use Cases

- Multiple VMs sharing a public IPv4 address.
- Development and testing.
- Private VMs requiring Internet access.
- Internal application servers.

Incoming connections normally require additional
DNAT and firewall rules.

---

## 5. Bridged Networking

### Implementation

The physical interface becomes a port of an
externally configured Linux bridge.

VM TAP interfaces connect to the same bridge.

```text
                DC Router
                    |
                  eno1
             Physical Uplink
                    |
                   br0
          +---------+---------+
          |         |         |
       Host Stack vnet0     vnet1
          |         |         |
          |        VM1       VM2
          |         |         |
         .10       .11       .12
```

### Addressing

```text
Network     : 203.0.113.0/24
DC Gateway  : 203.0.113.1

eno1        : No IP
br0         : 203.0.113.10/24

VM1         : 203.0.113.11/24
VM2         : 203.0.113.12/24
VM Gateway  : 203.0.113.1
```

### Host Responsibilities

- Layer 2 switching.
- Physical uplink management.
- Host management connectivity.

Host routing and NAT are not required for
ordinary bridged VM traffic.

### Packet Flow

```text
VM -> TAP -> br0 -> eno1 -> DC Router
```

### Libvirt Network XML

File: bridged-net.xml

```xml
<network>
  <name>bridged-net</name>
  <forward mode='bridge'/>
  <bridge name='br0'/>
</network>
```

The br0 interface must already exist on the host.

Libvirt does not configure the physical uplink
or host IP address in this configuration.

### VM Interface XML

Using a Libvirt network:

```xml
<interface type='network'>
  <source network='bridged-net'/>
  <model type='virtio'/>
</interface>
```

Directly referencing an existing bridge:

```xml
<interface type='bridge'>
  <source bridge='br0'/>
  <model type='virtio'/>
</interface>
```

### Use Cases

- Public-facing virtual servers.
- VPS hosting.
- Virtual router WAN interfaces.
- Direct physical network connectivity.

### Requirements

- Upstream support for VM MAC addresses.
- Appropriate IP allocation.
- Correct host bridge configuration.

Changing the physical uplink configuration on a
remote server may interrupt management access.

---

## 6. Isolated Networking

### Implementation

Libvirt creates an internal bridge without
external forwarding.

```text
              Debian Host
               Host Stack
                Optional
                    |
                  virbr1
          +---------+---------+
          |         |         |
        vnet0     vnet1     vnet2
          |         |         |
         VM1       VM2       VM3
```

### Characteristics

- No physical uplink.
- No external forwarding provided by Libvirt.
- No NAT.
- VM-to-VM communication is available.
- Host participation is optional.
- DHCP and DNS are optional.

### Libvirt Network XML

File: isolated-net.xml

```xml
<network>
  <name>isolated-net</name>
  <bridge name='virbr20'/>
</network>
```

The absence of a forward element defines
an isolated Libvirt network.

This example creates a Layer 2 network without
assigning an IP address to the host bridge.

### Isolated Network with Host IP and DHCP

```xml
<network>
  <name>internal-net</name>
  <bridge name='virbr21'/>
  <ip address='192.168.20.1'
      netmask='255.255.255.0'>
    <dhcp>
      <range start='192.168.20.100' end='192.168.20.200'/>
    </dhcp>
  </ip>
</network>
```

The host can participate in the internal network.

This configuration does not provide external
forwarding by default.

### VM Interface XML

```xml
<interface type='network'>
  <source network='isolated-net'/>
  <model type='virtio'/>
</interface>
```

### Packet Flow

```text
VM1 -> TAP -> Bridge -> TAP -> VM2
```

### Use Cases

- Private database networks.
- Storage networks.
- Cluster communication.
- Virtual router LAN interfaces.
- Internal application networks.

---

## 7. Routed Networking

### Implementation

Libvirt creates an internal bridge and configures
the host to route traffic without NAT.

```text
                DC Router
                    |
                  eno1
              203.0.113.10
                    |
          +-------------------+
          |    Debian Host    |
          |    IP Routing     |
          |      No NAT       |
          +-------------------+
                    |
              198.51.100.1/29
                    |
                 virbr2
              |          |
            vnet0      vnet1
              |          |
             VM1        VM2
              .2         .3
```

### Addressing

```text
Host Uplink : 203.0.113.10/24
DC Gateway  : 203.0.113.1

VM Subnet   : 198.51.100.0/29
Bridge IP   : 198.51.100.1/29

VM1         : 198.51.100.2/29
VM2         : 198.51.100.3/29
VM Gateway  : 198.51.100.1
```

### Required Upstream Route

```text
Destination : 198.51.100.0/29
Next Hop    : 203.0.113.10
```

The datacenter router must forward traffic for
the VM subnet toward the Debian host.

### Libvirt Network XML

File: routed-net.xml

```xml
<network>
  <name>routed-net</name>
  <forward mode='route' dev='eno1'/>
  <bridge name='virbr30'/>
  <ip address='198.51.100.1' netmask='255.255.255.248'/>
</network>
```

### VM Interface XML

```xml
<interface type='network'>
  <source network='routed-net'/>
  <model type='virtio'/>
</interface>
```

### Packet Flow

```text
VM -> TAP -> Bridge -> Host Routing -> eno1
```

### Characteristics

- The host acts as the VM gateway.
- The host performs IP forwarding.
- No address translation is performed.
- VM MAC addresses are not exposed upstream.
- Public or private VM subnets can be used.
- Appropriate upstream routing is required.

### Use Cases

- Routed public IP blocks.
- VPS hosting.
- Multiple routed VM subnets.
- Host-based firewall policies.

---

## 8. Direct Networking with Macvtap

### Implementation

Macvtap connects a VM directly to a lower network
interface without a separate Linux bridge.

```text
                DC Router
                    |
                  eno1
              203.0.113.10
                    |
           +--------+--------+
           |                 |
        macvtap0          macvtap1
           |                 |
          QEMU              QEMU
           |                 |
          VM1               VM2
          .11               .12
```

### Characteristics

- No separate Linux bridge is required.
- The host IP can remain on the physical interface.
- VMs have independent MAC addresses.
- VM MAC addresses are visible upstream.
- Host routing and NAT are not required.
- Direct VM-to-host communication through the
  lower interface is normally restricted.

### Macvtap Modes

| Mode | Behavior |
| --- | --- |
| bridge | Local switching between compatible endpoints |
| vepa | Local endpoint traffic sent through the external switch |
| private | Prevents communication between local endpoints |
| passthrough | Exclusive lower-interface attachment for one endpoint |

VEPA requires reflective relay support on the
external switch for local endpoint communication.

Macvtap passthrough mode is not PCI passthrough.

### VM Interface XML

```xml
<interface type='direct'>
  <source dev='eno1' mode='bridge'/>
  <model type='virtio'/>
</interface>
```

### Libvirt Network XML

```xml
<network>
  <name>direct-net</name>
  <forward mode='bridge'>
    <interface dev='eno1'/>
  </forward>
</network>
```

### Packet Flow

```text
VM -> QEMU -> Macvtap -> Physical Interface
```

### Host Communication Limitation

```text
Host Stack
     |
    eno1
     |
  macvtap0
     |
     VM

Direct host-to-VM communication is restricted.
```

Possible solutions:

- Add a second VM interface on an internal bridge.
- Configure a separate host-side Macvlan interface.
- Use traditional bridged networking instead.

### Use Cases

- Direct external network attachment.
- Virtual router WAN connectivity.
- Independent VM IP and MAC addresses.

---

## 9. Virtual Router Deployment

Routing and firewall responsibilities can be
assigned to a dedicated virtual machine.

Supported router operating systems include:

- VyOS.
- MikroTik CHR.
- Debian.
- Ubuntu.
- pfSense.
- OPNsense.

### Architecture

```text
                   Internet
                       |
                   DC Router
                       |
                     eno1
                       |
                    br-wan
                 |         |
             Host Stack  vnet0
                           |
                          eth0
                    +-------------+
                    |  Router VM  |
                    | Routing     |
                    | Firewall    |
                    | NAT         |
                    | DHCP        |
                    +-------------+
                          eth1
                           |
                         vnet1
                           |
                        br-lan
                 +---------+---------+
                 |         |         |
                VM1       VM2       VM3
```

### Network Responsibilities

| Component | Responsibility |
| --- | --- |
| Debian Host | Virtualization and switching |
| br-wan | External Layer 2 connectivity |
| br-lan | Internal Layer 2 connectivity |
| Router VM | Routing, firewall, NAT and DHCP |
| Guest VMs | Application services |

### Router VM Interface XML

WAN interface:

```xml
<interface type='bridge'>
  <source bridge='br-wan'/>
  <model type='virtio'/>
</interface>
```

LAN interface:

```xml
<interface type='network'>
  <source network='lan-net'/>
  <model type='virtio'/>
</interface>
```

### Internal Network XML

```xml
<network>
  <name>lan-net</name>
  <bridge name='br-lan'/>
</network>
```

The LAN bridge does not require a host IP address.

The virtual router provides the VM gateway and
can provide DHCP and DNS services.

### Addressing Example

```text
Debian Host : 203.0.113.10/24

Router WAN  : 203.0.113.11/24
Router LAN  : 192.168.10.1/24

VM1         : 192.168.10.10/24
VM2         : 192.168.10.20/24
VM3         : 192.168.10.30/24

VM Gateway  : 192.168.10.1
```

### Operational Considerations

- Keep host management access independent.
- Configure router VM autostart.
- Consider VM startup dependencies.
- Avoid conflicting DHCP servers.
- Router failure affects dependent networks.
- Upstream IP and MAC policies must be respected.

---

## 10. Multiple Internal Networks

### Separate Bridges

Each internal network uses a separate bridge
and a separate router interface.

```text
                  Router VM
             +-------+-------+
             |       |       |
           eth1    eth2    eth3
             |       |       |
           br10    br20    br30
             |       |       |
            VMs     VMs     VMs
```

### VLAN-aware Bridge

Multiple logical networks share one bridge
and one router trunk interface.

```text
                  Router VM
                      |
                    eth1
                      |
                  VLAN Trunk
                      |
              VLAN-aware Bridge
           +----------+----------+
           |          |          |
        VLAN 10    VLAN 20    VLAN 30
           |          |          |
          VMs        VMs        VMs
```

VLANs provide Layer 2 segmentation.

The router provides inter-VLAN routing and
firewall policies.

VLAN traffic can remain entirely inside the host.
Physical switch VLAN configuration is only required
when those VLANs extend to the physical network.

---

## 11. Libvirt Network Management

### List Networks

```sh
virsh net-list --all
```

### Network Information

```sh
virsh net-info nat-net
```

### Display Network XML

```sh
virsh net-dumpxml nat-net
```

### Define a Persistent Network

```sh
virsh net-define nat-net.xml
```

### Start a Network

```sh
virsh net-start nat-net
```

### Enable Autostart

```sh
virsh net-autostart nat-net
```

### Disable Autostart

```sh
virsh net-autostart nat-net --disable
```

### Edit a Network

```sh
virsh net-edit nat-net
```

Persistent configuration changes may require
a network restart.

### Create a Transient Network

```sh
virsh net-create nat-net.xml
```

A transient network does not have a persistent
Libvirt definition.

### Stop a Network

```sh
virsh net-destroy nat-net
```

### Remove a Persistent Definition

```sh
virsh net-undefine nat-net
```

Stopping an active network may interrupt
connectivity for attached virtual machines.

---

## 12. Virtual Machine Interface Management

### List VM Interfaces

```sh
virsh domiflist VM1
```

### Attach a Libvirt Network

```sh
virsh attach-interface VM1 --type network --source nat-net --model virtio --live --config
```

### Attach an Existing Bridge

```sh
virsh attach-interface VM1 --type bridge --source br0 --model virtio --live --config
```

### Detach an Interface

```sh
virsh detach-interface VM1 --type network --mac 52:54:00:12:34:56 --live --config
```

### Configuration Scope

| Option | Description |
| --- | --- |
| --live | Modify the running VM |
| --config | Modify the persistent VM configuration |
| --live --config | Modify both configurations |

Live attachment requires a running VM and
appropriate device hotplug support.

### Display Interface Statistics

```sh
virsh domifstat VM1 vnet0
```

### Display DHCP Leases

```sh
virsh net-dhcp-leases nat-net
```

### Display Guest IP Addresses

```sh
virsh domifaddr VM1
```

IP address discovery depends on the available
DHCP lease, guest agent or ARP information.

---

## 13. Network Troubleshooting

### Physical and Virtual Interfaces

```sh
ip -br link
```
```sh
ip -br address
```
```sh
ip -s link
```

### Bridge Ports

```sh
bridge link show
```

### Forwarding Database

```sh
bridge fdb show
```

### VLAN Configuration

```sh
bridge vlan show
```

### Routing Table

```sh
ip route show
```
```sh
ip rule show
```

### Route Lookup

```sh
ip route get 8.8.8.8
```

### Neighbor Table

```sh
ip neigh show
```

### IP Forwarding

```sh
sysctl net.ipv4.ip_forward
```

### Firewall and NAT Rules

```sh
nft list ruleset
```

For systems using an iptables backend:

```sh
iptables -S
```
```sh
iptables -t nat -S
```

### Connection Tracking

```sh
conntrack -L
```

### Listening Services

```sh
ss -lntup
```

### Packet Capture

```sh
tcpdump -eni eno1
```
```sh
tcpdump -eni virbr0
```
```sh
tcpdump -eni vnet0
```

### Libvirt Network Status

```sh
virsh net-list --all
```
```sh
virsh net-info nat-net
```
```sh
virsh net-dumpxml nat-net
```

### Troubleshooting Sequence

```text
1. Guest NIC status
2. Guest IP configuration
3. Guest routing table
4. TAP or Macvtap interface
5. Bridge port membership
6. VLAN configuration
7. Gateway connectivity
8. Host IP forwarding
9. Firewall and NAT rules
10. Physical uplink
11. Upstream routing and policies
12. DNS resolution
```

Not every step applies to every network mode.

---

## 14. Network Mode Comparison

| Feature | NAT | Bridged | Isolated | Routed | Macvtap |
| --- | --- | --- | --- | --- | --- |
| Linux Bridge | Yes | Yes | Yes | Yes | No |
| Physical Bridge Port | No | Yes | No | No | N/A |
| Host Routing | Yes | No | No | Yes | No |
| Host NAT | Yes | No | No | No | No |
| VM Gateway | Host | External | Optional | Host | External |
| Host Communication | Yes | Yes | Optional | Yes | Restricted |
| External Access | Yes | Yes | No | Yes | Yes |
| Upstream VM MAC | No | Yes | No | No | Yes |
| Additional Upstream Route | No | Usually No | N/A | Yes | Usually No |
| Libvirt DHCP | Optional | No | Optional | Optional | No |

The table describes typical configurations.

Actual connectivity depends on IP addressing,
routing, firewall rules and upstream policies.

---

## 15. Network Selection

| Requirement | Implementation |
| --- | --- |
| Single public IPv4 address | NAT |
| Direct physical network access | Bridged |
| Internal private network | Isolated |
| Routed public IP block | Routed |
| Direct attachment without a bridge | Macvtap |
| Dedicated network gateway | Router VM |
| Multiple internal networks | Separate Bridges |
| Scalable Layer 2 segmentation | VLAN-aware Bridge |

---

## 16. Architecture Summary

```text
NAT:
VM -> TAP -> Bridge -> Host Routing + NAT -> NIC

Bridged:
VM -> TAP -> Bridge -> Physical NIC

Isolated:
VM -> TAP -> Internal Bridge

Routed:
VM -> TAP -> Bridge -> Host Routing -> NIC

Macvtap:
VM -> Macvtap -> Physical NIC

Virtual Router:
VM -> Internal Bridge -> Router VM -> WAN Bridge
```

---

## 17. Advanced Networking Topics

```text
KVM Networking
|
+-- Basic Networking
|   +-- VirtIO
|   +-- TAP
|   +-- Linux Bridge
|   +-- Libvirt Networks
|
+-- Connectivity
|   +-- NAT
|   +-- Bridged
|   +-- Isolated
|   +-- Routed
|   +-- Macvtap
|
+-- Network Services
|   +-- DHCP
|   +-- DNS
|   +-- Firewall
|   +-- Port Forwarding
|   +-- Virtual Router
|
+-- Network Segmentation
|   +-- VLAN Interfaces
|   +-- VLAN-aware Bridge
|   +-- Access Ports
|   +-- Trunk Ports
|   +-- Bridge VLAN Filtering
|
+-- Advanced Switching
|   +-- Open vSwitch
|   +-- Bonding
|   +-- Link Aggregation
|
+-- Overlay Networking
|   +-- VXLAN
|   +-- Geneve
|   +-- OVN
|
+-- Hardware Acceleration
|   +-- vhost-net
|   +-- Multiqueue VirtIO
|   +-- PCI Passthrough
|   +-- SR-IOV
|   +-- DPDK
|
+-- Operations
    +-- Monitoring
    +-- Troubleshooting
    +-- Performance Tuning
    +-- Network Security
    +-- High Availability
```

---


