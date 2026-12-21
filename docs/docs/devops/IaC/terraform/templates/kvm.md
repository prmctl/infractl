
# Provider
# Resource
## VM
```sh
resource "libvirt_domain" "web" {
  name        = "web-server-01"
  type        = "kvm"
  memory      = 2048
  memory_unit = "MiB"
  vcpu        = 2

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
  }
}
```

