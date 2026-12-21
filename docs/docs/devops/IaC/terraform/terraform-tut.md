
# Terraform Concepts

## Provider
An interface that enables Terraform to communicate with infrastructure, such as connecting to ArvanCloud or managing our own virtual machines.


We perform two tasks:
- Declare the provider and specify its version.
- Configure how Terraform connects to the infrastructure.

```sh
terraform {
  required_providers {
    libvirt = {
      source = "dmacvicar/libvirt"
    }
  }
}
provider "libvirt" {
  uri = "qemu:///system"
}
```

## Resource
An infrastructure component that we want to create, modify, or delete, such as a virtual machine, network, disk, or firewall.

```sh
resource "TYPE" "NAME" {
  argument = value
}
```
type : resource type
name : resource name
argument : resource info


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

## Variable & Output
We use variables to make changes to the infrastructure without modifying the main configuration.


### Variable
#### Define
variables.tf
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
sensitive : Hides the value from standard output.
validation : Validates the input value.
If we do not define a default value, we must provide the variable's value at runtime.


#### Use Variables
```sh
resource "libvirt_domain" "web" {
  name   = var.vm_name
  memory = var.vm_memory
  vcpu   = var.vm_cpu
}
```


#### Validation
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


#### Sensitive Data
```sh
variable "arvan_api_key" {
  type      = string
  sensitive = true
}
```
```sh
export TF_VAR_arvan_api_key="YOUR_API_KEY"
```


### Output



## State & Backend
Information about the resources managed by Terraform and their relationship to the actual infrastructure.


By default, Terraform stores information about the resources it manages 
in the following file: terraform.tfstate

This file contains information such as virtual machine IDs, networks, disks, and resource attributes.


## Configuration
Code that defines the desired state of the infrastructure.


## Terraform Architecture
terraform is a declarative tool we say what we want not how do it.
 

## Terraform Project Architecture
```sh
terraform-project/
├── main.tf
├── provider.tf
├── variables.tf
├── terraform.tfvars
└── outputs.tf
```

## terraform lifecycle
Write -->  terraform init --> terraform plan --> terraform apply --> update state

# HCL — HashiCorp Configuration Language

define a resource
```sh
resource "TYPE" "NAME" {
  argument = value
}
```

