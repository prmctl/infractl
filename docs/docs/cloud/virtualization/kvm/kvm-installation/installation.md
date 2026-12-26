
# Step 1. Pre Check Host OS

check distro 
```sh
cat /etc/os-release
```

check kernel version
```sh
uname -r
```

check cpu info
```sh
lscpu
```

check virualization capability
```sh
grep -Ec '(vmx|svm)' /proc/cpuinfo
```

check os run env(phycial or virtual)
```sh
systemd-detect-virt
```


check loaded modules
```sh
lsmod | grep kvm
```

intel module info
```sh
modinfo kvm_intel
```

```sh
ls -l /dev/kvm
```

check memory info
```sh
free -h
```

check disk info
```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
```




