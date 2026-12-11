
# Compile kernel




# 
Run vm With Qemu
```sh
qemu-system-x86_64 -m 256 -enable-kvm -cpu host -nographic -kernel /home/parham/kernel-lab/linux-7.1.10/arch/x86/boot/bzImage -drive file=/home/parham/kernel-lab/core-image-sato-qemux86-64.rootfs.ext4,if=virtio,format=raw -append "root=/dev/vda rw loglevel=7 console=ttyS0"
```






