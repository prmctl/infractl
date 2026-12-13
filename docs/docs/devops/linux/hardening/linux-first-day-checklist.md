# New Linux Server — Essential First-Day Checklist

**Scope:** Fresh Ubuntu 26.04 LTS server on a private organizational network. Most checks also apply to Ubuntu 24.04 LTS. Not a full hardening standard.

**Before starting:** Obtain console access, approved management subnet, hostname, DNS/NTP servers and repository details. Replace example values before executing commands. Keep the existing SSH session open until a new login and sudo access have been tested. Run only applicable steps.

## 1. Verify the server and network

- [ ] Confirm OS, hostname, IP addresses, routes, DNS and disk capacity against the provisioning request.

```bash
cat /etc/os-release
hostnamectl
ip -br address
ip route
ip -6 route
resolvectl status
lsblk -f
df -h
systemctl --failed
```

If the hostname is incorrect:

```bash
sudo hostnamectl set-hostname SERVER_NAME
```

Check `/etc/hosts` and organizational DNS records. Correct network settings through the existing network manager (e.g. Netplan); do not change remote network settings without console access. Verify resolution of required internal services using `getent hosts NAME`.

## 2. Configure time synchronization (NTP)

- [ ] Use the approved internal NTP servers and verify actual synchronization.

```bash
timedatectl status
systemctl is-active chrony.service systemd-timesyncd.service
```

Use the existing time service; do not enable two competing services. If neither exists, install the approved service (e.g. `sudo apt install chrony`).

**Chrony:** Edit `/etc/chrony/chrony.conf` or an included configuration file. Remove or replace unapproved `server`, `pool` and included source entries as required. Example:

```conf
server 10.10.30.10 iburst
server 10.10.30.11 iburst
```

```bash
sudo systemctl enable --now chrony.service
sudo systemctl restart chrony.service
chronyc sources -v
chronyc tracking
```

**systemd-timesyncd (alternative):**

```bash
sudo install -d /etc/systemd/timesyncd.conf.d
sudo tee /etc/systemd/timesyncd.conf.d/90-local.conf >/dev/null <<'CONF'
[Time]
NTP=10.10.30.10 10.10.30.11
FallbackNTP=
CONF
sudo systemctl enable --now systemd-timesyncd.service
sudo systemctl restart systemd-timesyncd.service
timedatectl timesync-status
```

Check for DHCP-provided or other unapproved time sources. Confirm synchronization after allowing time for convergence. Use UTC unless organizational policy requires another timezone (`sudo timedatectl set-timezone UTC`).

## 3. Update the operating system

- [ ] Verify approved repositories and install available updates.

```bash
apt-cache policy
sudo apt update
sudo apt upgrade
apt list --upgradable
```

Ensure the security repository or approved internal equivalent is enabled. Never bypass package signature verification. Investigate remaining security updates.

If no centralized patch management exists:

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

Verify the effective update policy and allowed origins, particularly with internal mirrors. If `/var/run/reboot-required` exists, schedule a reboot and verify the server afterward.

## 4. Establish administrative access

- [ ] Use a named administrative account, remove unauthorized access and verify sudo.

```bash
getent group sudo
getent passwd | awk -F: '$3 == 0 {print $1}'
sudo awk -F: '$2 == "" {print $1}' /etc/shadow
sudo visudo -c
```

Only root should have UID 0. Investigate empty password fields and unexpected accounts. Review provisioned SSH keys and remove unauthorized keys only after confirming replacement access. Do not delete system accounts.

If an approved named administrator does not already exist:

```bash
sudo adduser opsadmin
sudo usermod -aG sudo opsadmin
```

Use organizational IAM if required. Change any temporary provisioning passwords that remain usable; do not reuse shared credentials.

## 5. Disable SSH password authentication

- [ ] Verify key-based access before disabling password authentication and remote root login.

If SSH is required but not installed: `sudo apt install openssh-server`.

On the administrator workstation (generate a key only if an approved key is not already available):

```bash
ssh-keygen -t ed25519
ssh-copy-id opsadmin@SERVER_IP
ssh opsadmin@SERVER_IP
sudo -v
```

If password-based key transfer is unavailable, install the public key through the console or approved provisioning system. Ensure `~/.ssh` has mode 700 and `authorized_keys` has mode 600 with correct ownership. Verify the server host key fingerprint through a trusted channel.

On the server, keep the current session open:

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

Test a new SSH session and `sudo -v` before closing the original session. Review conflicting configuration and Match blocks; use `sshd -T -C` with actual connection attributes where applicable. If PAM-based MFA is required, use the approved MFA configuration instead of blindly disabling keyboard-interactive authentication.

## 6. Enable the host firewall

- [ ] Allow only required inbound connections from approved sources.

If UFW is the approved firewall and no other host firewall manager is in use:

```bash
sudo apt install ufw
sudo ufw status numbered
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 10.10.10.0/24 to any port 22 proto tcp
sudo ufw enable
sudo ufw status verbose
```

Replace the management subnet before applying. Review existing rules and remove unauthorized broad allows. Add approved application and IPv6 rules as needed; verify IPv6 firewall coverage. Test a new SSH connection. For container hosts, separately verify published ports and forwarding rules. Do not enable a competing firewall or apply this generic policy to routers.

## 7. Review services and basic OS protections

- [ ] Confirm that only required services listen on the network and AppArmor is active.

```bash
sudo ss -tulnp
systemctl list-units --type=service --state=running
systemctl list-sockets
sudo aa-status
sysctl kernel.randomize_va_space
```

Disable only confirmed unnecessary services and their activating sockets where applicable. Preserve infrastructure agents, networking and provisioning services. ASLR should normally be 2; investigate unexpected values. Preserve default AppArmor enforcing profiles and investigate if protection is disabled.

## 8. Verify persistent logging

- [ ] Ensure system and authentication logs survive reboot.

```bash
sudo journalctl --disk-usage
sudo journalctl --list-boots
```

If journald is not already configured for persistent storage:

```bash
sudo install -d /etc/systemd/journald.conf.d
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
```

Use the existing organizational log collector if required. Verify receipt of a test event, not just agent installation. Ensure adequate disk capacity and approved retention.



```bash
hostnamectl
timedatectl status
sudo sshd -t
sudo ufw status verbose
sudo ss -tulnp
sudo aa-status
systemctl --failed
sudo journalctl -p err -b --no-pager
df -h
```

Skip SSH or UFW commands if the corresponding component is not used. Investigate errors rather than assuming every logged error is a failure.

## Recovery notes

If access is lost, use the console. Restore the previous SSH configuration (or remove the newly created drop-in if it did not exist before), run `sudo sshd -t`, and reload SSH. Correct the offending firewall rule rather than permanently disabling the firewall. Keep copies of existing configuration files before editing them.

**Boundary:** Advanced audit rules, filesystem restrictions, service sandboxing, encryption and CIS compliance belong in the separate enterprise hardening runbook. This checklist is for initial provisioning, not a compliance certification. Commands have not been tested on the target server.
