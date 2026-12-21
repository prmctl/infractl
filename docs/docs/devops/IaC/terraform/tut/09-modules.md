
A module is a reusable collection of Terraform code.

Imagine a company where different teams need to create virtual machines. Instead of having each team write its own code, we design a standard virtual machine module that can be reused across teams.

- __Root Module__: The directory where we run Terraform.
- __Child Module__: A collection of Terraform code that is called by the root module.

```sh
terraform-project/
├── main.tf
├── provider.tf
├── outputs.tf
└── modules/
    └── vm/
        ├── main.tf
        ├── variables.tf
        ├── versions.tf
        └── outputs.tf
```


use module
in __main.tf__
```sh
module "web" {
  source = "./modules/vm"
  name   = "web-01"
  memory = 2048
  cpu    = 2
}

module "database" {
  source = "./modules/vm"
  name   = "db-01"
  memory = 8192
  cpu    = 4
}
```


get output module
```sh
output "web_id" {
  value = module.web.vm_id
}
```

module can call from git repo
```sh
module "web" {
  source = "git::https://git.example.com/infra/vm.git?ref=v1.0.0"

  name   = "web-01"
  memory = 2048
  cpu    = 2
}
```
```sh
terraform init
```