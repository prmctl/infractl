# Linux Hardening Runbook — Ubuntu 26.04 LTS

**Scope:** Fresh Ubuntu 26.04 LTS server on a private network, without direct inbound Internet access.

**Assumptions:** General-purpose server, not a router or Kubernetes node; SSH administration, sudo access, console access and trusted repositories. Commands use Bash. Replace example usernames and addresses with actual values. Apply application-specific controls only when applicable.

## 1. Update & Package Management

Verify that repositories are trusted and that `resolute-security` or its approved internal equivalent is enabled. Do not bypass signature verification.

```bash
cat /etc/apt/sources.list.d/ubuntu.sources
sudo apt update && sudo apt upgrade
```

If centralized patch management is unavailable, enable automatic security updates:

```bash
sudo apt install unattended-upgrades
sudo tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
CONF
sudo tee /etc/apt/apt.conf.d/99-local-no-auto-reboot >/dev/null <<'CONF'
Unattended-Upgrade::Automatic-Reboot "false";
CONF
sudo systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
sudo unattended-upgrade --dry-run
```

If `/var/run/reboot-required` exists, reboot at an appropriate time before proceeding. Do not remove default packages without a specific reason.

## 2. Users, Sudo, SSH & PAM

### 2.1 Administrative account

Use the existing named administrative account if available. Otherwise:

```bash
sudo adduser opsadmin
sudo usermod -aG sudo opsadmin
```

Review human accounts and sudo membership. Do not remove system accounts.

```bash
getent passwd | awk -F: '$3 >= 1000 && $3 < 65534 {print $1,$7}'
getent group sudo
sudo visudo -c
```

Restrict sudo to authorized administrators. Avoid shared accounts and unnecessary `NOPASSWD: ALL` privileges.

### 2.2 SSH

If SSH administration is required and the server is not installed:

```bash
sudo apt install openssh-server
```

On the administrator's workstation, generate a key if needed and copy the public key:

```bash
ssh-keygen -t ed25519
ssh-copy-id opsadmin@SERVER_IP
ssh opsadmin@SERVER_IP
sudo -v
```

If password-based key transfer is unavailable, install the public key through the console in the user's `~/.ssh/authorized_keys`. Ensure user ownership, directory mode 700 and file mode 600.

**Keep the existing SSH session open.** After verifying key-based login and sudo, run on the server:

```bash
sudo tee /etc/ssh/sshd_config.d/00-local-hardening.conf >/dev/null <<'CONF'
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
CONF
sudo sshd -t && sudo systemctl reload ssh.service
sudo sshd -T | grep -E '^(permitrootlogin|pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|permitemptypasswords) '
```

Test login and sudo from a new terminal. Verify that effective settings match the configuration above; investigate conflicting settings or Match blocks. If PAM-based MFA is used, configure keyboard-interactive authentication according to that policy.

### 2.3 Passwords and PAM

Use long, unique passwords for local password-enabled accounts, preferably at least 14 characters. If no centralized policy exists, enforce minimum length through PAM:

```bash
sudo apt install libpam-pwquality
sudo install -d /etc/security/pwquality.conf.d
printf 'minlen = 14\n' | sudo tee /etc/security/pwquality.conf.d/99-local.conf
```

Verify that `pam_pwquality.so` is enabled in `/etc/pam.d/common-password`. If necessary, enable the relevant profile using `sudo pam-auth-update`. This policy applies to subsequent password changes. Replace existing weak passwords. With key-only SSH, do not introduce global PAM lockouts or mandatory periodic password expiration without an organizational requirement.

## 3. Firewall, Network & Services

### 3.1 Firewall

Use the console or retain the existing SSH session. Replace `10.10.10.0/24` with the actual management subnet or bastion address. Add a corresponding IPv6 rule if management uses IPv6.

```bash
sudo apt install ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 10.10.10.0/24 to any port 22 proto tcp
sudo ufw enable
sudo ufw status verbose
```

Test SSH from a new session. Allow application ports only from authorized sources. For example, if HTTPS is actually required from an application subnet:

```bash
sudo ufw allow from 10.10.20.0/24 to any port 443 proto tcp
```

Do not apply this example to a bare server. Cover IPv6 rules as applicable. If Docker is used, separately verify actual forwarding and published-port rules.

### 3.2 Services

```bash
sudo ss -tulnp
systemctl list-units --type=service --state=running
systemctl list-sockets
```

Disable only confirmed unnecessary services or sockets using `sudo systemctl disable --now NAME.service` or the corresponding socket unit. Do not indiscriminately remove networking services, cloud-init or infrastructure agents.

## 4. Permissions, Kernel & AppArmor

### 4.1 File permissions

```bash
sudo stat -c '%a %U:%G %n' /etc/passwd /etc/group /etc/shadow /etc/gshadow /etc/sudoers
sudo visudo -c
```

`passwd` and `group` are normally root-owned with mode 644; `shadow` and `gshadow` normally have mode 640, owner root and group shadow (or more restrictive permissions); `sudoers` normally has mode 440 and owner root. Correct only actual discrepancies. Private SSH keys and secret files must not be readable by unauthorized users. Do not recursively change system-wide permissions.

### 4.2 Kernel / Sysctl

For a general-purpose server that does not perform routing, check forwarding, redirect acceptance, source routing and ASLR:

```bash
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
sysctl net.ipv4.conf.all.accept_redirects net.ipv4.conf.default.accept_redirects
sysctl net.ipv6.conf.all.accept_redirects net.ipv6.conf.default.accept_redirects
sysctl net.ipv4.conf.all.accept_source_route net.ipv4.conf.default.accept_source_route
sysctl kernel.randomize_va_space
```

If values differ from the following baseline and the server role does not require them, configure:

```bash
sudo tee /etc/sysctl.d/90-local-hardening.conf >/dev/null <<'CONF'
net.ipv4.ip_forward = 0
net.ipv6.conf.all.forwarding = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
kernel.randomize_va_space = 2
CONF
sudo sysctl -p /etc/sysctl.d/90-local-hardening.conf
```

Check redirect and source-routing settings on existing interfaces as well. Add interface-specific settings if necessary. Do not disable IPv6 merely because it is unused. Adapt this network baseline for VPNs, routers and container hosts.

### 4.3 AppArmor

```bash
sudo aa-status
```

Keep Ubuntu's default AppArmor protection enabled and preserve default enforcing profiles. If disabled, investigate why. If the service is installed but disabled:

```bash
sudo systemctl enable --now apparmor.service
```

Enabling the service alone is insufficient if AppArmor is disabled at kernel level. Custom profiles are not required for a bare server.

## 5. Logging, Audit & NTP

### 5.1 Logging

Use the existing journald service. If logs are not already persistent, configure retention across reboots:

```bash
sudo mkdir -p /etc/systemd/journald.conf.d
sudo tee /etc/systemd/journald.conf.d/90-local.conf >/dev/null <<'CONF'
[Journal]
Storage=persistent
CONF
sudo systemctl restart systemd-journald
sudo journalctl --flush
```

```bash
sudo journalctl -u ssh.service -n 30 --no-pager
sudo journalctl _COMM=sudo -n 30 --no-pager
sudo journalctl --disk-usage
```

If centralized logging is available, forward authentication and system logs according to organizational policy. Installing rsyslog separately is not mandatory.

### 5.2 Audit (conditional)

For a minimal baseline, SSH and sudo event logging in the journal is sufficient. If auditing sensitive file changes is required, enable auditd:

```bash
sudo apt install auditd
sudo tee /etc/audit/rules.d/50-local.rules >/dev/null <<'CONF'
-w /etc/passwd -p wa -k identity
-w /etc/group -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/sudoers -p wa -k privilege
-w /etc/sudoers.d/ -p wa -k privilege
-w /etc/ssh/sshd_config -p wa -k ssh_config
-w /etc/ssh/sshd_config.d/ -p wa -k ssh_config
CONF
sudo systemctl enable --now auditd
sudo augenrules --load
sudo auditctl -l
```

Install auditd only when operational or organizational requirements justify it. SSH audit paths assume OpenSSH is installed.

### 5.3 NTP

```bash
timedatectl status
systemctl is-active chrony.service systemd-timesyncd.service
```

Use the existing time synchronization service. Do not install and enable two competing services. For chrony, check `chronyc tracking` and `chronyc sources -v`. For timesyncd, check `timedatectl timesync-status`. On an isolated network, configure a trusted internal NTP server in the existing service. Verify that the clock is synchronized.

## 6. Application, Secrets & Backup

Apply this section when applications or persistent data are introduced:

- Run services under dedicated non-root accounts unless elevated privileges are explicitly required.
- Expose only required interfaces and ports; restrict access through the firewall.
- Change default passwords and enable authentication and TLS for sensitive communications.
- Do not store secrets in Git, command-line arguments or publicly readable files. Use the organizational secret manager or restricted files (e.g., mode 600 or 640 with a dedicated group).
- Back up data and configuration needed for recovery. Restrict backup access and test restoration. Full-machine backups are not mandatory for stateless servers reproducible from images or infrastructure as code.

## 7. Final Validation

```bash
sudo apt update
apt list --upgradable
sudo sshd -t
sudo ufw status verbose
sudo ss -tulnp
sudo aa-status
systemctl --failed
timedatectl status
```

Skip the sshd check if SSH is not installed. If patches require a reboot, reboot and repeat final validation.



## Rollback

If access is lost, use the console. For SSH, remove or correct `00-local-hardening.conf`, validate with `sudo sshd -t`, and reload SSH. For firewall issues, correct the offending rule; disable the firewall entirely only temporarily from the console if necessary. For sysctl, correct the local configuration and explicitly restore previous values, or remove the local file and reboot. For PAM, revert the local change. Verify new administrative access before closing the original session.

**Out of scope:** SSH port changes, Fail2ban, AIDE, antivirus, GRUB passwords, full-disk encryption, disabling USB or IPv6, and full CIS Level 2 implementation, unless specifically required.

**Limitation:** This is a practical operational baseline, not a CIS compliance certification. Commands have not been executed or tested on the target server.
