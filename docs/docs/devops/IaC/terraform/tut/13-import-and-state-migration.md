

Imagine you join a company that has 200 virtual machines. All of these machines have already been created manually.

The goal is to bring them under Terraform management without recreating them.

Step 1 : Importing an Existing Resource (find and import existed resources)

1.1view vms list
```sh
virsh list --all
```

1.2find vm id
```sh
virsh domuuid web-01
```

1.3show vm info
```sh
virsh dumpxml web-01
```

Step 2 : import resource in imports.tf file

```sh
import {
  to = libvirt_domain.web

  id = "a32b48f0-7d1e-4c1a-98f2-e82441b435cd"
}
```

```sh
terraform plan -generate-config-out=generated.tf
```
```sh
terraform plan
```
```sh
terraform apply
```

if resource already exist but name is changed

```sh
moved {
  from = libvirt_domain.web
  to   = libvirt_domain.frontend
}
```

transfer resource to a module

```sh
moved {
  from = libvirt_domain.frontend
  to   = module.web.libvirt_domain.vm
}
```