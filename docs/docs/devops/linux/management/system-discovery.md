


# Check OS And Kernel Version


distro info
```sh
cat /etc/os-release
```

check kernel version
```sh
uname -r
```

check processor architecture
```sh
uname -m
```

general system info
```sh
hostnamectl
```

# Check Hardware

cpu
```sh
lscpu
```
```sh
nproc
```

memory
```sh
free -h
```

storage
```sh
lsblk -f
```
```sh
df -hT
```
```sh
findmnt
```

```sh
systemd-detect-virt
```

# Network 
```sh
ip -br link
```
```sh
ip -br addr
```
```sh
ip route
```
```sh
ip -6 route
```

```sh
cat /etc/resolv.conf
```

```sh
resolvectl status
```
```sh
getent hosts deb.debian.org
```

```sh
sudo ss -tulnp
```


# Identity And Access Discovery

```sh
whoami
id
who
```

```sh
getent passwd
```

```sh
getent group sudo
```

```sh
sudo -l
```

# Service Discovery

```sh
systemctl list-units --type=service --state=running
```

```sh
systemctl list-unit-files --type=service --state=enabled
```

```sh
systemctl --failed
```

# Firewall Discovery

```sh
sudo nft list ruleset
```

```sh
sudo iptables -S
sudo ip6tables -S
```

```sh
sudo ufw status verbose
```

# Time Discovery

```sh
date
timedatectl
```

# System Health Discovery

```sh
uptime
```
```sh
systemctl is-system-running
```

```sh
sudo journalctl -b -p err --no-pager
```

```sh
sudo dmesg --level=err,warn
```

```sh
sudo dmesg --level=err,warn
```



# Notes
## Script For Check All
[Linux system discovery script](../../../../artifacts/linux/)
```sh
chmod +x system-discovery.sh
```
```sh
sudo ./system-discovery.sh
```

## General Command for Check All
```sh
sudo bash <<'EOF'
export LC_ALL=C
export SYSTEMD_COLORS=0
export SYSTEMD_PAGER=cat

section() {
    printf '\n\033[1;34m'
    printf '%s\n' '============================================================'
    printf ' %s\n' "$1"
    printf '%s\n' '============================================================'
    printf '\033[0m'
}

run() {
    printf '\n\033[1;36m--- %s ---\033[0m\n' "$1"
    shift

    if ! command -v "$1" >/dev/null 2>&1; then
        printf '\033[1;33m[SKIP] Command not installed: %s\033[0m\n' "$1"
        return 0
    fi

    "$@" 2>&1
    local rc=$?

    if [ "$rc" -ne 0 ]; then
        printf '\033[1;33m[NOTICE] Exit status: %s\033[0m\n' "$rc"
    fi

    return 0
}

section "LINUX SYSTEM DISCOVERY REPORT"

printf 'Hostname       : %s\n' "$(hostname)"
printf 'Generated      : %s\n' "$(date -Is)"
printf 'Execution User : %s\n' "$(whoami)"
printf 'Login User     : %s\n' "${SUDO_USER:-root}"
printf 'Mode           : Read-only assessment\n'

section "01. OPERATING SYSTEM"

run "Distribution" cat /etc/os-release
run "Kernel Version" uname -r
run "Architecture" uname -m
run "System Identity" hostnamectl
run "Virtualization" systemd-detect-virt

section "02. CPU INFORMATION"

run "CPU Details" lscpu
run "Available CPU Count" nproc

section "03. MEMORY INFORMATION"

run "RAM and Swap Usage" free -h
run "Swap Devices" swapon --show

section "04. STORAGE AND FILESYSTEMS"

run "Block Devices" lsblk -f
run "Filesystem Usage" df -hT
run "Inode Usage" df -ih
run "Mounted Filesystems" findmnt -o TARGET,SOURCE,FSTYPE
run "Persistent Mounts" cat /etc/fstab

section "05. NETWORK CONFIGURATION"

run "Network Interfaces" ip -br link
run "IP Addresses" ip -br addr
run "IPv4 Routes" ip -4 route
run "IPv6 Routes" ip -6 route
run "Neighbor Table" ip neigh
run "DNS Configuration" cat /etc/resolv.conf
run "Local Hosts" cat /etc/hosts
run "DNS Resolver Status" resolvectl status
run "Internet Connectivity" ping -c 2 -W 2 1.1.1.1
run "DNS Resolution Test" timeout 10 getent hosts deb.debian.org

section "06. USERS AND ACCESS CONTROL"

run "Execution User" id
run "Login User" id "${SUDO_USER:-root}"
run "Active Sessions" who

printf '\n\033[1;36m--- Local User Accounts ---\033[0m\n'

printf '%-22s %-8s %-25s %s\n' USERNAME UID HOME SHELL

awk -F: '{
    printf "%-22s %-8s %-25s %s\n", $1,$3,$6,$7
}' /etc/passwd

run "Sudo Group" getent group sudo
run "Sudo Permissions" sudo -l -U "${SUDO_USER:-root}"

section "07. SYSTEM SERVICES"

run "Running Services" systemctl list-units --type=service --state=running --no-pager
run "Enabled Services" systemctl list-unit-files --type=service --state=enabled --no-pager
run "Failed Units" systemctl --failed --no-pager

section "08. NETWORK SOCKETS"

run "Listening TCP Ports" ss -ltnp
run "Listening UDP Ports" ss -lunp
run "Socket Statistics" ss -s

section "09. FIREWALL CONFIGURATION"

run "NFTables Ruleset" nft list ruleset
run "IPTables Backend" iptables --version
run "IPv4 Rules" iptables-save
run "IPv6 Rules" ip6tables-save
run "UFW Status" ufw status verbose
run "Firewalld State" firewall-cmd --state
run "Firewalld Zones" firewall-cmd --get-active-zones

section "10. DATE AND TIME"

run "Current Date" date
run "Time Configuration" timedatectl
run "Chrony Status" chronyc tracking

section "11. SYSTEM HEALTH"

run "Uptime and Load" uptime
run "System State" systemctl is-system-running
run "Process Summary" ps -eo pid,ppid,user,stat,comm --sort=pid

printf '\n\033[1;36m--- Top 10 CPU Consumers ---\033[0m\n'
ps -eo pid,user,%cpu,%mem,comm --sort=-%cpu | head -n 11

printf '\n\033[1;36m--- Top 10 Memory Consumers ---\033[0m\n'
ps -eo pid,user,%cpu,%mem,comm --sort=-%mem | head -n 11

section "12. SYSTEM LOGS"

run "Current Boot Errors - Last 50" journalctl -b -p err -n 50 --no-pager
run "Kernel Warnings and Errors" dmesg --level=err,warn
run "Journal Disk Usage" journalctl --disk-usage

section "13. PACKAGE MANAGEMENT"

run "Package Database Audit" dpkg --audit
run "Held Packages" apt-mark showhold
run "Cached Upgradable Packages" apt list --upgradable

printf '\n\033[1;36m--- Reboot Requirement ---\033[0m\n'

if [ -f /var/run/reboot-required ]; then
    printf '\033[1;33m[WARN] Reboot required.\033[0m\n'
    [ ! -f /var/run/reboot-required.pkgs ] || cat /var/run/reboot-required.pkgs
else
    echo "No reboot-required marker found."
fi

section "14. DISCOVERY SUMMARY"

printf 'Hostname       : %s\n' "$(hostname)"
printf 'Kernel         : %s\n' "$(uname -r)"
printf 'Architecture   : %s\n' "$(uname -m)"
printf 'CPU Count      : %s\n' "$(nproc)"
printf 'Total RAM      : %s\n' "$(free -h | awk '/^Mem:/ {print $2}')"
printf 'Root Disk Usage: %s\n' "$(df -h / | awk 'NR==2 {print $5}')"
printf 'System State   : %s\n' "$(systemctl is-system-running 2>/dev/null)"

section "END OF REPORT"

printf '\033[1;32m[INFO] Discovery completed.\033[0m\n'
printf '\033[1;32m[INFO] No system configuration was changed.\033[0m\n'
EOF

```