
# Installation

```sh
sudo apt update
```
```sh
sudo apt install -y curl gnupg lsb-release
```


add HashiCorp GPG Keys
```sh
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
```

add HashiCorp repositories
```sh
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
```

update package list
```sh
sudo apt update
```
```sh
apt-cache madison terraform
```

install specific version
```sh
sudo apt install terraform=1.9.8-1
```

check terraform version 
```sh
terraform version
```


lock version(do not update)
```sh
sudo apt-mark hold terraform
```

```sh
terraform version
```