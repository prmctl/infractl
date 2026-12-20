# Network Connectivity Models

## 1. Introduction

Network connectivity models describe how devices
and network segments communicate with each other
and with external networks.

They determine:

- How traffic is forwarded.
- Where routing takes place.
- Which device acts as the gateway.
- Whether address translation is required.
- Which networks are accessible.
- How network isolation is implemented.

These concepts apply to both physical and virtual
network environments.

---

## 2. Fundamental Components

| Component | Description |
| --- | --- |
| Switch | Connects devices at Layer 2. |
| Bridge | Connects Layer 2 network segments. |
| Router | Connects different IP networks. |
| Gateway | Next-hop device used to reach other networks. |
| Uplink | Connection to an upstream network. |
| Firewall | Controls network traffic according to security policies. |
| NAT | Translates source or destination addresses. |
| VLAN | Provides logical Layer 2 segmentation. |
| Subnet | Defines a logical IP network. |

A switch forwards Ethernet frames using MAC addresses.

A router forwards IP packets between networks.

A bridge does not require an IP address to perform
Layer 2 forwarding.

---

## 3. Bridged Connectivity

### Concept

Devices are connected directly to the same Layer 2
network through a switch or bridge.

No intermediate routing or address translation
is required between devices in the same subnet.

### Architecture

```text
              Internet
                  |
                Router
            203.0.113.1
                  |
                Switch
        +---------+---------+
        |         |         |
      Host A    Host B    Host C
        .10       .20       .30
```

### Addressing

```text
Network : 203.0.113.0/24
Gateway : 203.0.113.1

Host A  : 203.0.113.10
Host B  : 203.0.113.20
Host C  : 203.0.113.30
```

### Characteristics

- Operates at Layer 2.
- Devices share the same broadcast domain.
- Devices in the same subnet communicate directly.
- Each device has its own MAC and IP address.
- An upstream router provides external connectivity.
- No intermediate NAT is required.

### Use Cases

- Traditional Ethernet LANs.
- Direct connection to datacenter networks.
- Public-facing servers.
- Virtual machines connected to physical networks.
- Virtual router WAN connectivity.

### Limitations

- Devices share a broadcast domain.
- Upstream MAC address restrictions may apply.
- External connectivity depends on upstream policies.

---

## 4. Routed Connectivity

### Concept

Different IP networks communicate through a router.

The router forwards packets between networks without
requiring address translation.

### Architecture

```text
       Network A
     192.168.10.0/24
             |
           Switch
             |
      192.168.10.1
        +---------+
        | Router  |
        +---------+
      192.168.20.1
             |
           Switch
             |
       Network B
     192.168.20.0/24
```

### Packet Flow

```text
Host A -> Switch -> Router -> Switch -> Host B
```

```text
Before Routing:

Source      : 192.168.10.10
Destination : 192.168.20.10

After Routing:

Source      : 192.168.10.10
Destination : 192.168.20.10
```

IP addresses remain unchanged during ordinary routing.

Layer 2 headers are rewritten for each routed hop.

### Characteristics

- Operates at Layer 3.
- Connects different IP subnets.
- Separates Layer 2 broadcast domains.
- Requires appropriate routing tables.
- Requires a valid return path.
- Does not inherently require NAT.
- Supports public and private IP networks.

### Use Cases

- Enterprise networks.
- Communication between departments.
- Datacenter networks.
- Routed public IP blocks.
- Inter-VLAN routing.
- Multi-site networks.

### Limitations

- Requires correct routing configuration.
- Requires appropriate gateway configuration.
- Firewall policies may restrict communication.

---

## 5. NAT-based Connectivity

### Concept

A gateway performs address translation between
networks.

A common deployment allows multiple private devices
to share a single public IPv4 address.

### Architecture

```text
                Internet
                    |
                DC Router
                    |
              203.0.113.10
           +---------------+
           |    Gateway    |
           | Routing + NAT |
           +---------------+
              192.168.1.1
                    |
                  Switch
          +---------+---------+
          |         |         |
        Host A    Host B    Host C
          .10       .20       .30
```

### Addressing

```text
External IP : 203.0.113.10
Internal IP : 192.168.1.1/24

Host A      : 192.168.1.10
Host B      : 192.168.1.20
Host C      : 192.168.1.30

Gateway     : 192.168.1.1
```

### Packet Flow

```text
Host -> Switch -> Gateway -> NAT -> Internet
```

```text
Before NAT:

Source      : 192.168.1.10
Destination : 8.8.8.8

After NAT:

Source      : 203.0.113.10
Destination : 8.8.8.8
```

### NAT Types

| Type | Description |
| --- | --- |
| SNAT | Translates the source address. |
| DNAT | Translates the destination address. |
| PAT / NAPT | Translates addresses and transport-layer ports. |
| Static NAT | Provides a fixed address mapping. |
| Dynamic NAT | Uses dynamically allocated address mappings. |

Masquerading is a form of dynamic source NAT that
uses the outgoing interface address.

Port forwarding commonly uses DNAT.

### Characteristics

- Usually combined with IP routing.
- Conserves public IPv4 addresses.
- Can translate IP addresses and transport ports.
- Commonly uses connection tracking.
- Incoming access requires appropriate mappings
  and firewall policies.
- NAT itself is not a firewall.

### Use Cases

- Home networks.
- Enterprise Internet gateways.
- Virtual machine Internet access.
- Private datacenter networks.
- Container networks.
- Publishing internal services.

### Limitations

- Reduces end-to-end address transparency.
- Can complicate incoming connections.
- May affect protocols that embed IP addresses.
- Introduces translation state and processing overhead.

---

## 6. Isolated Connectivity

### Concept

Devices communicate within a restricted network
without connectivity to external networks.

Isolation can be implemented physically or logically.

### Architecture

```text
             Isolated Network
                    |
                  Switch
          +---------+---------+
          |         |         |
        Host A    Host B    Host C
          .10       .20       .30

          No External Connectivity
```

### Addressing

```text
Network : 192.168.100.0/24

Host A  : 192.168.100.10
Host B  : 192.168.100.20
Host C  : 192.168.100.30

Gateway : Not required for local communication
```

### Characteristics

- Devices communicate within the isolated network.
- No external connectivity is provided by design.
- A default gateway is not required for local traffic.
- Isolation can be physical or logical.
- External access requires a separately configured path.

### Implementation Methods

- Physically separate switches.
- Separate virtual switches.
- VLANs without inter-VLAN routing.
- Firewall policies.
- Network namespaces.

### Use Cases

- Database networks.
- Storage networks.
- Cluster communication.
- Security testing.
- Internal application networks.
- Air-gapped environments.

### Limitations

- No external connectivity by default.
- External services require controlled access.
- Logical isolation depends on correct configuration.

Logical network isolation is not necessarily equivalent
to a physical air gap.

---

## 7. Host-only Connectivity

### Concept

A virtual network allows communication between
virtual machines and their virtualization host
without providing external network access by default.

### Architecture

```text
             Physical Host
              Host Stack
            192.168.50.1
                  |
            Virtual Switch
          +-------+-------+
          |       |       |
         VM1     VM2     VM3
         .10     .20     .30
```

### Characteristics

- VMs can communicate with each other.
- VMs can communicate with the host.
- No external connectivity by default.
- Host routing or NAT can be configured separately.
- Specific to virtualized networking environments.

### Use Cases

- Local development.
- VM management.
- Testing environments.
- Host-to-guest communication.

### Difference from Isolated Networking

An isolated network does not necessarily include
the virtualization host.

A host-only network explicitly includes the host
as a network participant.

Terminology varies between virtualization platforms.

---

## 8. Dedicated Router Design

### Concept

Routing, NAT, firewalling and other network services
are assigned to a dedicated physical or virtual router.

The underlying switches primarily provide
Layer 2 connectivity.

### Architecture

```text
                 Internet
                     |
                 WAN Switch
                     |
                    WAN
            +----------------+
            |     Router     |
            | Routing        |
            | NAT            |
            | Firewall       |
            | VPN            |
            +----------------+
                    LAN
                     |
                 LAN Switch
             +-------+-------+
             |       |       |
           Host A  Host B  Host C
```

### Characteristics

- Centralized network management.
- Separation of switching and routing functions.
- Supports multiple internal networks.
- NAT is optional.
- Firewall policies control network access.
- Can support VLANs, VPNs and dynamic routing.

### Implementation Examples

- Cisco routers.
- MikroTik RouterOS.
- VyOS.
- Linux-based routers.
- pfSense.
- OPNsense.

### Use Cases

- Enterprise network gateways.
- Datacenter firewalls.
- Virtualized infrastructure.
- Multi-network environments.
- Centralized security management.

This design can combine bridged, routed, NAT-based
and isolated connectivity.

---

## 9. Network Segmentation

### Concept

Network segmentation divides a network into
smaller logical or physical segments.

VLAN is a common Layer 2 segmentation mechanism.

### Architecture

```text
               Router
                  |
              VLAN Trunk
                  |
             VLAN Switch
        +---------+---------+
        |         |         |
     VLAN 10   VLAN 20   VLAN 30
        |         |         |
    Management   Web     Database
```

### Example

| VLAN | Subnet | Purpose |
| --- | --- | --- |
| 10 | 192.168.10.0/24 | Management |
| 20 | 192.168.20.0/24 | Web Servers |
| 30 | 192.168.30.0/24 | Database |

### Characteristics

- Each VLAN represents a separate broadcast domain.
- VLANs can share physical network infrastructure.
- IEEE 802.1Q provides VLAN tagging.
- Access ports typically carry one untagged VLAN.
- Trunk ports typically carry multiple VLANs.
- Communication between VLANs requires routing.

VLAN is a segmentation mechanism, not a replacement
for routing, bridging or NAT.

---

## 10. Overlay Networking

### Concept

An overlay network creates logical connectivity
on top of an existing network called the underlay.

### Architecture

```text
       Endpoint A              Endpoint B
            |                       |
       Tunnel Endpoint         Tunnel Endpoint
            |                       |
            +------ IP Network -----+
                    Underlay

            <---- Logical Tunnel --->
                     Overlay
```

### Technologies

- VXLAN
- Geneve
- GRE

### Characteristics

- Logical connectivity is separated from the
  underlying physical topology.
- Encapsulation carries traffic across the underlay.
- Can extend logical networks across physical hosts.
- Supports scalable virtual network designs.

### Use Cases

- Cloud infrastructure.
- Multi-tenant datacenters.
- Distributed virtualization.
- Software-defined networking.

---

## 11. Network Implementation Technologies

Connectivity models describe the network design.

Implementation technologies determine how that
design is realized.

### Switching Technologies

| Technology | Environment |
| --- | --- |
| Physical Ethernet Switch | Physical Networking |
| Linux Bridge | Linux |
| Open vSwitch | Software Networking |
| VMware vSwitch | VMware |
| Hyper-V Virtual Switch | Microsoft Hyper-V |

### Direct Network Attachment

| Technology | Description |
| --- | --- |
| Macvlan | Creates virtual interfaces with independent MAC addresses. |
| Macvtap | Provides direct virtual machine network attachment through a lower interface. |
| PCI Passthrough | Assigns a physical PCI device directly to a VM. |
| SR-IOV | Provides hardware-backed virtual functions. |

Macvtap, PCI Passthrough and SR-IOV are attachment
technologies rather than general connectivity models.

---

## 12. Connectivity Model Comparison

| Feature | Bridged | Routed | NAT | Isolated | Host-only |
| --- | --- | --- | --- | --- | --- |
| Layer 2 Connectivity | Yes | Within subnet | Within subnet | Yes | Yes |
| Layer 3 Forwarding | Not inherent | Yes | Usually | No | No |
| Address Translation | No | No | Yes | No | No |
| External Connectivity | Possible | Possible | Possible | No | No |
| External Return Route | Usually not additional | Required | To translated address | N/A | N/A |
| Shared Broadcast Domain | Yes | Per subnet | Per subnet | Per segment | Yes |
| Host Participation | Optional | Optional | Optional | Optional | Yes |

The table describes typical configurations.

Actual connectivity depends on addressing, routing,
firewall policies and implementation details.

---

## 13. Network Design Selection

| Requirement | Design |
| --- | --- |
| Direct Layer 2 connectivity | Bridged |
| Communication between IP subnets | Routed |
| Shared public IPv4 address | NAT-based |
| No external connectivity | Isolated |
| Local host and VM communication | Host-only |
| Centralized routing and firewall | Dedicated Router |
| Multiple logical network segments | VLAN |
| Logical networks across physical hosts | Overlay |
| Direct VM hardware access | PCI Passthrough / SR-IOV |

---

## 14. Combined Network Design

Different connectivity models and technologies
can coexist within a single infrastructure.

```text
                  Internet
                      |
                  WAN Switch
                      |
                Dedicated Router
                Routing + NAT
                      |
                  VLAN Trunk
                      |
                  LAN Switch
          +-----------+-----------+
          |           |           |
       VLAN 10     VLAN 20     VLAN 30
          |           |           |
      Management     Web       Database
```

This design combines:

- Layer 2 switching.
- Layer 3 routing.
- Network address translation.
- Network segmentation.
- Firewall policies.
- Dedicated router architecture.

---

## 15. Conceptual Classification

```text
Network Design
|
+-- Connectivity Models
|   +-- Bridged
|   +-- Routed
|   +-- NAT-based
|   +-- Isolated
|   +-- Host-only
|
+-- Network Segmentation
|   +-- Physical Segmentation
|   +-- VLAN
|   +-- Private VLAN
|
+-- Gateway Architecture
|   +-- Dedicated Router
|   +-- Virtual Router
|   +-- Virtual Firewall
|
+-- Overlay Networking
|   +-- VXLAN
|   +-- Geneve
|   +-- GRE
|
+-- Implementation Technologies
    +-- Physical Switch
    +-- Virtual Switch
    +-- Linux Bridge
    +-- Open vSwitch
    +-- Macvtap
    +-- PCI Passthrough
    +-- SR-IOV
```

This classification is a conceptual learning framework,
not a formal industry-standard taxonomy.

---

## 16. Key Concepts

```text
Switching    = Layer 2 Frame Forwarding

Routing      = Layer 3 Packet Forwarding

NAT          = Address Translation

Isolation    = Connectivity Restriction

Segmentation = Logical or Physical Network Separation

VLAN         = Layer 2 Segmentation

Overlay      = Logical Network over an Underlying Network

Gateway      = Next Hop to Other Networks

Uplink       = Connection to an Upstream Network
```

Network design defines how communication should occur.

Implementation technologies define how that
communication is provided.

Connectivity models and networking mechanisms are
not necessarily mutually exclusive.

---
