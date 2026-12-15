
#!/usr/bin/env bash

# ==========================================
# Linux System Discovery
# Read-only server assessment
# ==========================================

export LC_ALL=C

# Colors
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    BLUE='\033[1;34m'
    CYAN='\033[1;36m'
    GREEN='\033[1;32m'
    YELLOW='\033[1;33m'
    RED='\033[1;31m'
    RESET='\033[0m'
else
    BLUE=''
    CYAN=''
    GREEN=''
    YELLOW=''
    RED=''
    RESET=''
fi

# Helper functions

section() {
    printf "\n${BLUE}"
    printf '%s\n' "============================================================"
    printf ' %s\n' "$1"
    printf '%s\n' "============================================================"
    printf "${RESET}"
}

subsection() {
    printf "\n${CYAN}--- %s ---${RESET}\n" "$1"
}

info() {
    printf "${GREEN}[INFO]${RESET} %s\n" "$1"
}

warn() {
    printf "${YELLOW}[WARN]${RESET} %s\n" "$1"
}

run() {
    local description="$1"
    shift

    subsection "$description"

    if ! command -v "$1" >/dev/null 2>&1; then
        warn "Command not available: $1"
        return 0
    fi

    "$@" 2>&1
    local status=$?

    if [[ $status -ne 0 ]]; then
        warn "Command exited with status: $status"
    fi

    return 0
}

# Root privilege check

if [[ $EUID -ne 0 ]]; then
    warn "Running without root privileges."
    warn "Some information may be unavailable."
fi

section "LINUX SYSTEM DISCOVERY REPORT"

info "Hostname: $(hostname)"
info "Generated: $(date -Is)"
info "Execution user: $(whoami)"
info "Original user: ${SUDO_USER:-$(whoami)}"
info "Mode: Read-only assessment"

# ==========================================
# 01. Operating System
# ==========================================

section "01. OPERATING SYSTEM"

run "Distribution Information" cat /etc/os-release
run "Kernel Version" uname -r
run "Architecture" uname -m
run "System Identity" hostnamectl
run "Virtualization Type" systemd-detect-virt

# ==========================================
# 02. CPU
# ==========================================

section "02. CPU INFORMATION"

run "CPU Details" lscpu
run "Available CPU Count" nproc

# ==========================================
# 03. Memory
# ==========================================

section "03. MEMORY INFORMATION"

run "Memory Usage" free -h
run "Swap Devices" swapon --show

# ==========================================
# 04. Storage
# ==========================================

section "04. STORAGE AND FILESYSTEMS"

run "Block Devices" lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
run "Filesystem Usage" df -hT
run "Mounted Filesystems" findmnt -o TARGET,SOURCE,FSTYPE
run "Persistent Mount Configuration" cat /etc/fstab
run "Inode Usage" df -ih

# ==========================================
# 05. Network
# ==========================================

section "05. NETWORK CONFIGURATION"

run "Network Interfaces" ip -br link
run "IP Addresses" ip -br addr
run "IPv4 Routing Table" ip -4 route
run "IPv6 Routing Table" ip -6 route
run "Neighbor Table" ip neigh
run "DNS Configuration" cat /etc/resolv.conf
run "Local Hosts Configuration" cat /etc/hosts

if command -v resolvectl >/dev/null 2>&1; then
    run "DNS Resolver Status" resolvectl status
fi

run "External ICMP Connectivity" ping -c 2 -W 2 1.1.1.1
run "DNS Resolution Test" timeout 10 getent hosts deb.debian.org

# ==========================================
# 06. Users and Permissions
# ==========================================

section "06. USERS AND ACCESS CONTROL"

run "Current Execution User" id

if [[ -n "${SUDO_USER:-}" ]]; then
    run "Original Login User" id "$SUDO_USER"
fi

run "Active Login Sessions" who

subsection "Local User Accounts"

printf "%-22s %-8s %-25s %s\n" \
    "USERNAME" "UID" "HOME" "SHELL"

awk -F: '{
    printf "%-22s %-8s %-25s %s\n",
    $1, $3, $6, $7
}' /etc/passwd

run "Sudo Group Members" getent group sudo

if [[ $EUID -eq 0 && -n "${SUDO_USER:-}" ]]; then
    run "Login User Sudo Permissions" sudo -l -U "$SUDO_USER"
elif [[ $EUID -eq 0 ]]; then
    run "Root Sudo Permissions" sudo -l
else
    run "Current User Sudo Permissions" sudo -n -l
fi

# ==========================================
# 07. Services
# ==========================================

section "07. SYSTEM SERVICES"

run "Running Services" \
    systemctl list-units \
    --type=service --state=running --no-pager

run "Enabled Services" \
    systemctl list-unit-files \
    --type=service --state=enabled --no-pager

run "Failed Units" systemctl --failed --no-pager

# ==========================================
# 08. Listening Ports
# ==========================================

section "08. NETWORK SOCKETS"

run "Listening TCP Sockets" ss -ltnp
run "Listening UDP Sockets" ss -lunp
run "Socket Statistics" ss -s

# ==========================================
# 09. Firewall
# ==========================================

section "09. FIREWALL CONFIGURATION"

if command -v nft >/dev/null 2>&1; then
    run "NFTables Ruleset" nft list ruleset
else
    info "nft command is not available."
fi

if command -v iptables >/dev/null 2>&1; then
    run "IPTables Backend" iptables --version
    run "IPv4 Filter Rules" iptables -S
    run "IPv4 NAT Rules" iptables -t nat -S
else
    info "iptables command is not available."
fi

if command -v ip6tables >/dev/null 2>&1; then
    run "IPv6 Filter Rules" ip6tables -S
fi

if command -v ufw >/dev/null 2>&1; then
    run "UFW Status" ufw status verbose
fi

if command -v firewall-cmd >/dev/null 2>&1; then
    run "Firewalld State" firewall-cmd --state
    run "Firewalld Active Zones" firewall-cmd --get-active-zones
fi

# ==========================================
# 10. Date and Time
# ==========================================

section "10. DATE AND TIME"

run "Current Date" date
run "Time Configuration" timedatectl

if command -v chronyc >/dev/null 2>&1; then
    run "Chrony Synchronization" chronyc tracking
fi

# ==========================================
# 11. System Health
# ==========================================

section "11. SYSTEM HEALTH"

run "Uptime and Load Average" uptime
run "System State" systemctl is-system-running
run "Process Summary" ps -eo pid,ppid,user,stat,comm --sort=pid

subsection "Top 10 CPU Consumers"

ps -eo pid,user,%cpu,%mem,comm --sort=-%cpu | head -n 11

subsection "Top 10 Memory Consumers"

ps -eo pid,user,%cpu,%mem,comm --sort=-%mem | head -n 11

# ==========================================
# 12. System Logs
# ==========================================

section "12. SYSTEM LOGS"

run "Current Boot Errors - Last 50" \
    journalctl -b -p err -n 50 --no-pager

run "Kernel Warnings and Errors" \
    dmesg --level=err,warn

run "Journal Disk Usage" journalctl --disk-usage

# ==========================================
# 13. Package Status
# ==========================================

section "13. PACKAGE MANAGEMENT"

run "Package Database Audit" dpkg --audit
run "Held Packages" apt-mark showhold
run "Cached Upgradable Packages" apt list --upgradable

subsection "Reboot Requirement"

if [[ -f /var/run/reboot-required ]]; then
    warn "System reboot is required."

    if [[ -f /var/run/reboot-required.pkgs ]]; then
        cat /var/run/reboot-required.pkgs
    fi
else
    info "No reboot-required marker found."
fi

# ==========================================
# Report Summary
# ==========================================

section "14. DISCOVERY SUMMARY"

info "Hostname: $(hostname)"
info "Kernel: $(uname -r)"
info "Architecture: $(uname -m)"
info "CPU Count: $(nproc)"

if command -v free >/dev/null 2>&1; then
    info "Total RAM: $(free -h | awk '/^Mem:/ {print $2}')"
fi

info "Root Filesystem Usage: $(df -h / | awk 'NR==2 {print $5}')"

if command -v systemctl >/dev/null 2>&1; then
    info "System State: $(systemctl is-system-running 2>/dev/null)"
fi

info "Completed: $(date -Is)"

section "END OF REPORT"

info "No system configuration was changed."
