## SSH Hardening

### 1. Enforce Public Key Authentication

Ensure an authorized SSH key is already configured and keep the current SSH session open.

Create a dedicated SSH hardening configuration:

```bash
sudo tee /etc/ssh/sshd_config.d/00-key-only.conf > /dev/null <<'EOF'
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthenticationMethods publickey
PermitRootLogin no
EOF
```

The `00-` prefix gives these settings precedence over `50-cloud-init.conf`.

Ensure the following directive is enabled in `/etc/ssh/sshd_config` before conflicting settings:

```ini
Include /etc/ssh/sshd_config.d/*.conf
```

### 2. Validate and Apply

```bash
sudo sshd -t && sudo systemctl reload ssh
```

### 3. Verify Configuration

```bash
sudo sshd -T | grep -E '^(pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|authenticationmethods|permitrootlogin) '
```

Expected output:

```text
pubkeyauthentication yes
passwordauthentication no
kbdinteractiveauthentication no
authenticationmethods publickey
permitrootlogin no
```

### 4. Verify SSH Access

Test password authentication:

```bash
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive user@SERVER_IP
```

Expected result:

```text
Permission denied (publickey).
```

Verify key-based authentication:

```bash
ssh -o PreferredAuthentications=publickey user@SERVER_IP
```

### 5. Rollback

```bash
sudo mv /etc/ssh/sshd_config.d/00-key-only.conf /etc/ssh/sshd_config.d/00-key-only.conf.bak

sudo sshd -t && sudo systemctl reload ssh
```

> Rollback may re-enable password authentication.