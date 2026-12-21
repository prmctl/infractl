
# Variable
define variables on variables.tf file
```sh
variable "vm_name" {
  type        = string
  description = "Virtual machine name"
  default     = "web-01"
}

variable "vm_memory" {
  type    = number
  default = 2048
}

variable "vm_cpu" {
  type    = number
  default = 2
}
```

## Use Variables
```sh
resource "libvirt_domain" "web" {
  name   = var.vm_name
  memory = var.vm_memory
  vcpu   = var.vm_cpu
}
```

## Data Types
__string__ : "web-01"
__number__ :	4096
__bool__ :	true
__list(string)__ :	"[""web"", ""db""]"
__map(string)__	: "{""env"" = ""prod""}"
__set(string)__ :	A collection of unique values
__object__ :	A collection of structured attributes
__tuple__ :	A sequence of values with specified types



## Validation
Suppose we want to prevent users from defining a virtual machine with less than 1 GB of memory.
```sh
variable "vm_memory" {
  type    = number
  default = 2048
  validation {
    condition     = var.vm_memory >= 1024
    error_message = "Minimum RAM is 1024 MiB."
  }
}
```

## Manage Sensitive Data 
```sh
variable "arvan_api_key" {
  type      = string
  sensitive = true
}
```

```sh
export TF_VAR_arvan_api_key="YOUR_API_KEY"
```

Terraform recognizes environment variables with the following prefix:
```sh
TF_VAR_
```




# Output
It is used to retrieve information about the resources that have been created.

outputs.tf
```sh
output "server_id" {
  value = libvirt_domain.web.id
}

output "server_name" {
  value = libvirt_domain.web.name
}

output "server_cpu" {
  value = libvirt_domain.web.vcpu
}
```

show outputs
```sh
terraform output
```