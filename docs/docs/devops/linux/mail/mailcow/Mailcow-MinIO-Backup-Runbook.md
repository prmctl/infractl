# Runbook — Subfan Mailcow Backup to MinIO

**Schedule:** Daily at 02:30 Asia/Tehran (23:00 UTC on the preceding day).  
**Status:** Manual end-to-end backup and upload succeeded on 2026-12-26. Systemd units created; final timer re-enablement, object retention, decryption of the actual package and restore must still be confirmed.

## 1. Environment

| Component | Value |
|---|---|
| Mail server | `devops@192.168.1.13` / `mail.subfan.org` |
| OS | Ubuntu 24.04.5 LTS |
| Installation | `/opt/mailcow-dockerized` |
| Compose project | `mailcowdockerized` |
| MariaDB | 10.11 |
| MinIO console | `http://192.168.1.9:9001` |
| MinIO S3 API | `http://192.168.1.9:9000` |
| Bucket / policy | `mail-backup` |
| MinIO identity | Dedicated Mailcow backup user and service account |
| Linux upload account | `mailbackup` |
| GPG fingerprint | `C81D594A17E7844FD0AB64ECCDCCA754A41AF196` (shared with Stage) |
| Target retention | Versioning + Object Lock COMPLIANCE, 7 days |
| Backup helper | `/opt/mailcow-dockerized/helper-scripts/backup_and_restore.sh` |

Root runs the official Mailcow helper and encrypts the backup. The unprivileged mailbackup account only uploads. No new host packages or MinIO server changes are required; the official helper may download its backup Docker image.

## 2. MinIO provisioning

Open the existing MinIO console as an administrator.

1. **Buckets → Create Bucket:** `mail-backup`, Private, Versioning ON, Object Locking ON, Retention ON, COMPLIANCE, 7 Days. Quota initially OFF.
2. **Policies → Create Policy:** `mail-backup`, with the JSON below.
3. **Identity → Users:** create a dedicated user (e.g. `mailcow-backup-user`) and attach only the `mail-backup` policy.
4. Open that user → **Service Accounts → Create** a dedicated key (e.g. `mailcow-backup-key`). Store the generated access key ID and secret securely. Do not use the Stage key or the root/admin key.
5. Check the user is attached to the policy and the service account belongs to the correct user.

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["s3:GetBucketLocation"],
            "Resource": ["arn:aws:s3:::mail-backup"]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:AbortMultipartUpload",
                "s3:ListMultipartUploadParts"
            ],
            "Resource": ["arn:aws:s3:::mail-backup/*"]
        }
    ]
}
```

No GET, LIST or DELETE permissions. Do not attach broad built-in policies. Do not delete/recreate a populated bucket. The actual object retention metadata must be checked after upload.

## 3. Mailcow host prerequisites

Run on **mail.subfan.org** unless explicitly stated otherwise.

```bash
hostname
ip -br a
sudo docker compose ls
sudo docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
df -h
command -v curl gpg tar gzip sha256sum flock systemctl python3
curl --version
curl --help all | grep aws-sigv4
curl -I http://192.168.1.9:9000/minio/health/live

sudo ls -lh /opt/mailcow-dockerized/helper-scripts/backup_and_restore.sh
sudo du -sh /opt/mailcow-dockerized

sudo docker volume ls \
  --filter label=com.docker.compose.project=mailcowdockerized -q |
while read -r VOLUME; do
    DIR="$(sudo docker volume inspect --format '{{.Mountpoint}}' "$VOLUME")"
    echo "========== $VOLUME =========="
    sudo du -sh "$DIR"
done
```

Observed: curl 8.5.0 with SigV4, MinIO health HTTP 200, approximately 8.8 GB available on /var, installation 117 MB, Mailcow volumes approximately 312 MB.

## 4. Dedicated Linux account and credentials

Initial provisioning only; skip user creation if the account already exists.

```bash
sudo useradd --system --user-group --create-home \
  --home-dir /var/lib/mailbackup --shell /usr/sbin/nologin mailbackup

sudo passwd -l mailbackup
sudo chmod 700 /var/lib/mailbackup

sudo install -d -o mailbackup -g mailbackup -m 700 \
  /var/lib/mailbackup/config \
  /var/lib/mailbackup/backups \
  /var/lib/mailbackup/.gnupg

sudo install -d -o root -g mailbackup -m 750 /opt/mailbackup
sudo install -d -o root -g root -m 700 /var/lib/mailbackup-private

id mailbackup
getent passwd mailbackup
sudo -l -U mailbackup
```

No sudo or docker group membership.

```bash
if ! sudo test -e /var/lib/mailbackup/config/minio.conf; then
    sudo install -o mailbackup -g mailbackup -m 600 \
      /dev/null /var/lib/mailbackup/config/minio.conf
fi
sudo vim /var/lib/mailbackup/config/minio.conf
```

File content:

```ini
aws-sigv4 = "aws:amz:us-east-1:s3"
user = "ACTUAL_ACCESS_KEY_ID:ACTUAL_SECRET_KEY"
```

```bash
sudo chmod 600 /var/lib/mailbackup/config/minio.conf
sudo ls -l /var/lib/mailbackup/config/minio.conf
```

### Test upload and denied permissions

```bash
sudo -u mailbackup bash <<'BASH'
set -euo pipefail
umask 077

CONF="/var/lib/mailbackup/config/minio.conf"
FILE="/var/lib/mailbackup/backups/test.txt"
URL="http://192.168.1.9:9000/mail-backup/test-$(date +%s).txt"

echo "Mailcow Backup Test" > "$FILE"

echo "===== Upload ====="
curl --config "$CONF" -fsS --upload-file "$FILE" \
    -w "\nHTTP Status: %{http_code}\n" "$URL"

echo "===== Delete ====="
curl --config "$CONF" -sS -X DELETE \
    -w "\nHTTP Status: %{http_code}\n" "$URL"

echo "===== Download ====="
curl --config "$CONF" -sS \
    -w "\nHTTP Status: %{http_code}\n" "$URL"
BASH
```

Verified: PUT 200, DELETE 403, GET 403. The earlier failed bucket name was `mailcow-backup`; the actual name is `mail-backup`.

## 5. GPG public key

Reuse the existing Stage recovery key. Only the public key is installed on Mailcow.

### On trusted recovery workstation

```bash
# Use the existing key, not a new key.
KEY=C81D594A17E7844FD0AB64ECCDCCA754A41AF196
gpg --list-keys --fingerprint "$KEY"

# If public.asc is not already available:
# umask 077
# gpg --armor --export "$KEY" > ~/subfan-backup-keys/public.asc

scp ~/subfan-backup-keys/public.asc \
    devops@192.168.1.13:/tmp/mailbackup-public.asc
```

Keep the private key and passphrase in two secure independent locations. Never copy them to Mailcow or MinIO. Reusing the key simplifies recovery but ties the confidentiality of both backup sets to the same private key.

### On Mailcow

```bash
sudo install -d -o root -g root -m 700 \
  /var/lib/mailbackup-private/.gnupg

sudo install -o root -g mailbackup -m 640 \
  /tmp/mailbackup-public.asc /opt/mailbackup/public-key.asc

sudo gpg --homedir /var/lib/mailbackup-private/.gnupg \
  --batch --import /opt/mailbackup/public-key.asc

sudo gpg --homedir /var/lib/mailbackup-private/.gnupg \
  --list-keys --fingerprint

sudo gpg --homedir /var/lib/mailbackup-private/.gnupg \
  --list-secret-keys
```

Confirm fingerprint matches and secret-key list is empty.

## 6. First official backup test

The official helper requires a writable destination for its container operations. Only the temporary child directory is set to 777; the parent stays root-owned 700.

```bash
sudo bash <<'BASH'
set -euo pipefail
umask 077

DIR="/var/lib/mailbackup-private"
chmod 700 "$DIR"
WORK="$(mktemp -d "$DIR/test.XXXXXXXX")"

chmod 777 "$WORK"
trap 'chmod 700 -- "$WORK"' EXIT

cd /opt/mailcow-dockerized

echo "Backup directory: $WORK"

MAILCOW_BACKUP_LOCATION="$WORK" \
THREADS=2 \
./helper-scripts/backup_and_restore.sh backup all

chmod 700 "$WORK"

ls -lahR "$WORK"
du -sh "$WORK"
BASH

sudo docker ps --filter \
  label=com.docker.compose.project=mailcowdockerized \
  --format 'table {{.Names}}\t{{.Status}}'
```

Verified on 2026-12-26: official backup completed with six Zstandard archives and mailcow.conf, total 5.1 MB. MariaDB reported completed OK after falling back from io_uring to libaio. The helper downloaded `ghcr.io/mailcow/backup:latest`.

```text
mailcow-2026-12-26-13-37-34/
    .x86_64 (architecture marker, if generated)
    backup_crypt.tar.zst
    backup_mariadb.tar.zst
    backup_postfix.tar.zst
    backup_redis.tar.zst
    backup_rspamd.tar.zst
    backup_vmail.tar.zst
    mailcow.conf
```

Do not rename the timestamped folder. Do not make the parent directory or installation directory world-writable.

## 7. Production backup script

### /opt/mailbackup/backup.sh

The following is the script used in the successful manual Systemd run. All sensitive plaintext is confined to the root-only working directory. Upload is delegated to the restricted account using the existing curl config. On upload failure the encrypted package is retained.

```bash
sudo tee /opt/mailbackup/backup.sh > /dev/null <<'SCRIPT'
#!/bin/bash

set -euo pipefail
umask 077

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

MAILCOW_DIR="/opt/mailcow-dockerized"
PRIVATE_DIR="/var/lib/mailbackup-private"
GPG_HOME="$PRIVATE_DIR/.gnupg"
GPG_KEY="C81D594A17E7844FD0AB64ECCDCCA754A41AF196"

MINIO_URL="http://192.168.1.9:9000"
BUCKET="mail-backup"

STAMP="$(date -u +%Y-%m-%dT%H-%M-%SZ)"

log() {
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $*"
}

# Prevent concurrent execution
exec 9>"$PRIVATE_DIR/backup.lock"

if ! flock -n 9; then
    log "ERROR: Another backup is running"
    exit 1
fi

WORK="$(mktemp -d "$PRIVATE_DIR/run.XXXXXXXX")"

cleanup() {
    local rc=$?
    trap - EXIT
    rm -rf -- "$WORK"

    if [ "$rc" -ne 0 ]; then
        log "ERROR: Backup failed (exit=$rc)"
    fi

    exit "$rc"
}

trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

BACKUP_NAME="mailcow-$STAMP-${WORK##*.}.tar.gpg"
PACKAGE="$PRIVATE_DIR/$BACKUP_NAME"

DATA_DIR="$WORK/mailcow-data"

mkdir -m 777 "$DATA_DIR"

log "========== BACKUP STARTED =========="

# Official Mailcow backup
log "Starting Mailcow full backup"

cd "$MAILCOW_DIR"

MAILCOW_BACKUP_LOCATION="$DATA_DIR" \
THREADS=2 \
./helper-scripts/backup_and_restore.sh backup all

chmod 700 "$DATA_DIR"

# Verify expected backup files
shopt -s nullglob
SNAPSHOTS=("$DATA_DIR"/mailcow-*)

test "${#SNAPSHOTS[@]}" -eq 1

SNAPSHOT="${SNAPSHOTS[0]}"

test -d "$SNAPSHOT"
test -s "$SNAPSHOT/mailcow.conf"

for COMPONENT in crypt mariadb postfix redis rspamd vmail; do
    test -s "$SNAPSHOT/backup_$COMPONENT.tar.zst"
    log "Backup file verified: $COMPONENT"
done

# Verify compressed archives using the existing backup image
docker run --rm \
    --pull=never \
    --network none \
    --read-only \
    -v "$SNAPSHOT:/backup:ro" \
    --entrypoint /bin/bash \
    ghcr.io/mailcow/backup:latest \
    -c '
        set -e
        for FILE in /backup/*.tar.zst; do
            zstd -t "$FILE"
            tar --use-compress-program=zstd -tf "$FILE" >/dev/null
        done
    '

# Backup installation and configuration
log "Backing up Mailcow installation"

tar -czf "$WORK/mailcow-installation.tar.gz" \
    -C /opt mailcow-dockerized

gzip -t "$WORK/mailcow-installation.tar.gz"

# Record version and image information
{
    echo "Backup UTC: $STAMP"
    echo "Hostname: $(hostname)"
    docker --version
    docker compose version
    docker compose images
} > "$WORK/metadata.txt"

# Generate checksums
cd "$WORK"

find mailcow-data mailcow-installation.tar.gz metadata.txt \
    -type f -print0 |
    sort -z |
    xargs -0 sha256sum > SHA256SUMS

sha256sum -c SHA256SUMS

# Encrypt the complete backup
log "Encrypting backup package"

tar -cf - \
    mailcow-data \
    mailcow-installation.tar.gz \
    metadata.txt \
    SHA256SUMS |
    gpg \
        --homedir "$GPG_HOME" \
        --batch \
        --trust-model always \
        --recipient "$GPG_KEY" \
        --compress-algo none \
        --encrypt \
        --output "$WORK/$BACKUP_NAME"

test -s "$WORK/$BACKUP_NAME"

mv -- "$WORK/$BACKUP_NAME" "$PACKAGE"

log "Backup size: $(du -h "$PACKAGE" | cut -f1)"

sha256sum "$PACKAGE"

# Conservative single-PUT upload size limit
SIZE="$(stat -c %s "$PACKAGE")"

if (( SIZE > 4 * 1024 * 1024 * 1024 )); then
    log "ERROR: Package requires multipart upload"
    exit 1
fi

# Upload using the restricted Linux account
log "Uploading to MinIO"

runuser -u mailbackup -- bash -c '
    set -euo pipefail
    umask 077

    TMP="$(mktemp /var/lib/mailbackup/backups/upload.XXXXXXXX)"

    trap '\''rm -f -- "$TMP"'\'' EXIT

    cat > "$TMP"

    HTTP_CODE="$(curl \
        --config /var/lib/mailbackup/config/minio.conf \
        --fail-with-body \
        --silent \
        --show-error \
        --connect-timeout 15 \
        --max-time 3600 \
        --retry 3 \
        --retry-delay 5 \
        --upload-file "$TMP" \
        --output /dev/null \
        --write-out "%{http_code}" \
        "$1")"

    echo "MinIO HTTP Status: $HTTP_CODE"

    test "$HTTP_CODE" = "200"

' _ "$MINIO_URL/$BUCKET/$BACKUP_NAME" < "$PACKAGE"

log "Upload completed successfully"

rm -f -- "$PACKAGE"

log "Local backup removed"
log "Remote object: $BUCKET/$BACKUP_NAME"
log "========== BACKUP SUCCESS =========="
SCRIPT

sudo chown root:root /opt/mailbackup/backup.sh
sudo chmod 700 /opt/mailbackup/backup.sh
sudo bash -n /opt/mailbackup/backup.sh
```

## 8. Systemd service and timer

The following Python command writes both units (overwrites same-named units).

```bash
sudo python3 <<'PY'
from pathlib import Path
import subprocess

units = Path("/etc/systemd/system")

service = """[Unit]
Description=Mailcow Full Encrypted Backup to MinIO
Wants=network-online.target
After=network-online.target docker.service

[Service]
Type=oneshot
User=root
Group=root
ExecStart=/opt/mailbackup/backup.sh
UMask=0077
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7
TimeoutStartSec=4h
StandardOutput=journal
StandardError=journal
"""

timer = """[Unit]
Description=Daily Mailcow Backup at 02:30 Tehran Time

[Timer]
OnCalendar=*-*-* 02:30:00 Asia/Tehran
Persistent=true
AccuracySec=1s
RandomizedDelaySec=0
Unit=mailbackup.service

[Install]
WantedBy=timers.target
"""

for name, content in {
    "mailbackup.service": service,
    "mailbackup.timer": timer,
}.items():
    path = units / name
    path.write_text(content)
    path.chmod(0o644)
    print(f"Created: {path}")

subprocess.run(["systemctl", "daemon-reload"], check=True)
subprocess.run(
    ["systemd-analyze", "calendar", "*-*-* 02:30:00 Asia/Tehran"],
    check=True,
)
PY
```

### Validate and activate

```bash
sudo systemctl cat mailbackup.service mailbackup.timer
sudo systemd-analyze verify \
  /etc/systemd/system/mailbackup.service \
  /etc/systemd/system/mailbackup.timer

# Test the installed script before enabling scheduling:
sudo systemctl start mailbackup.service
sudo systemctl status mailbackup.service --no-pager
sudo journalctl -u mailbackup.service -n 100 --no-pager

# Only after successful manual execution:
sudo systemctl enable --now mailbackup.timer
sudo systemctl list-timers mailbackup.timer --all
sudo systemctl is-enabled mailbackup.timer
sudo systemctl is-active mailbackup.timer
```

A successful oneshot service becomes inactive (dead). The timer must be enabled and active (waiting). Persistent=true allows a missed run to be triggered after boot.

## 9. Verify first upload

Observed manual run on 2026-12-26:

```text
MinIO HTTP Status: 200
Upload completed successfully
Local backup removed
Remote object: mail-backup/mailcow-2026-12-26T13-39-28Z-J2TQ3cr4.tar.gpg
========== BACKUP SUCCESS ==========
```

Open MinIO Console → Object Browser → mail-backup.

- Confirm the object exists.
- Confirm Versioning and metadata `X-Amz-Object-Lock-Mode: COMPLIANCE` and retain-until date seven days after upload.
- Confirm a new backup object is produced every day.
- Download with separate recovery/admin credentials for integrity and restore testing.

The Stage backup runs at 03:00 Tehran; Mailcow runs at 02:30 Tehran. On long-running jobs these schedules may overlap.

## 10. Operations and troubleshooting

```bash
sudo systemctl start mailbackup.service
sudo systemctl status mailbackup.service --no-pager
sudo journalctl -u mailbackup.service -n 100 --no-pager
sudo journalctl -u mailbackup.service --since today --no-pager

sudo systemctl list-timers mailbackup.timer --all
sudo systemctl disable --now mailbackup.timer
sudo systemctl enable --now mailbackup.timer

sudo ls -lah /var/lib/mailbackup-private
sudo du -sh /var/lib/mailbackup-private
df -h /var /var/lib/docker
```

| Symptom | Action |
|---|---|
| PUT 403 | Confirm bucket is mail-backup, key matches dedicated user, policy is attached, and ARN matches bucket. |
| Backup directory not writable | Set only the temporary child directory to 777; keep root-only parent at 700. |
| Unexpected EOF | Check shell quotes and run bash -n on the script. |
| Backup image unavailable | Check connectivity to GHCR and local cached image; do not modify the running Mailcow services. |
| MariaDB io_uring EPERM | In the observed test it fell back successfully to libaio; verify completed OK and archive checks. |
| Missing/corrupt archive | Stop and inspect official helper output. Never upload an incomplete backup. |
| Upload failed | Encrypted TAR.GPG remains in /var/lib/mailbackup-private; check network, disk, credentials and size. |
| No daily object | Check timer active/enabled, journal and available disk space. |
| Package > 4 GiB | Current script intentionally fails before upload; implement multipart upload or a compatible approved client. |

For a failed upload, retry the retained encrypted file using the same account. Do not use root's MinIO credentials.

```bash
# Replace with the exact retained package basename.
FILE=mailcow-YYYY-MM-DDTHH-MM-SSZ-RANDOM.tar.gpg

sudo bash -s -- "$FILE" <<'BASH'
set -euo pipefail
FILE="$1"
[[ "$FILE" =~ ^mailcow-[0-9T:-]+Z-[[:alnum:]]+\.tar\.gpg$ ]]
PKG="/var/lib/mailbackup-private/$FILE"
test -s "$PKG"
(( $(stat -c %s "$PKG") <= 4 * 1024 * 1024 * 1024 ))

runuser -u mailbackup -- bash -c '
    set -euo pipefail
    umask 077
    TMP="$(mktemp /var/lib/mailbackup/backups/upload.XXXXXXXX)"
    trap '\''rm -f -- "$TMP"'\'' EXIT
    cat > "$TMP"
    CODE="$(curl --config /var/lib/mailbackup/config/minio.conf \
        --fail-with-body --silent --show-error --connect-timeout 15 \
        --max-time 3600 --upload-file "$TMP" --output /dev/null \
        --write-out "%{http_code}" "$1")"
    echo "HTTP $CODE"
    test "$CODE" = 200
' _ "http://192.168.1.9:9000/mail-backup/$FILE" < "$PKG"
BASH
```

Check the remote object before deleting the retained local package. Retrying the same key can create another immutable version.

### Remove obsolete plaintext test files

Only after a downloaded production package has been successfully decrypted/validated, inspect test directories and remove the exact obsolete test paths. The original manual tests were not automatically cleaned.

```bash
sudo ls -ld /var/lib/mailbackup-private/test.*
# Known initial successful test location; remove only after confirmation:
# sudo rm -rf -- /var/lib/mailbackup-private/test.PqYMulAL
# Known initial failed test location; inspect before removal:
# sudo ls -lah /var/lib/mailbackup-private/test.JX4ytSRs
```

Never use a broad wildcard deletion under the private directory; failed production uploads and the keyring may be present.

## 11. Recovery / restore

**Use a clean, isolated recovery server. Never run restore on the live source.** The actual restore has not yet been tested.

### Download and decrypt

Download the known-good exact object version from MinIO using independent authorized recovery credentials on a trusted workstation/recovery host. Compare the encrypted package SHA256 against the original backup journal if available. If the private key is not already imported:

```bash
gpg --import /secure/path/private.asc
gpg --list-secret-keys --fingerprint
```

Decrypt in a private directory. Only extract trusted archives; inspect member paths before extraction, particularly when recovering after an incident.

```bash
umask 077
PACKAGE="$HOME/Downloads/mailcow-2026-12-26T13-39-28Z-J2TQ3cr4.tar.gpg"
WORK="$(mktemp -d "$HOME/mailcow-restore.XXXXXXXX")"
cd "$WORK"

sha256sum "$PACKAGE"
gpg --output mailcow.tar --decrypt "$PACKAGE"

tar -tf mailcow.tar
tar -xf mailcow.tar

sha256sum -c SHA256SUMS

gzip -t mailcow-installation.tar.gz
tar -tzf mailcow-installation.tar.gz > installation-file-list.txt

ls -lah mailcow-data/
cat metadata.txt
```

Package contents:

```text
mailcow-data/mailcow-<timestamp>/    # Original official recovery folder
mailcow-installation.tar.gz          # Installation, configuration, certificates
metadata.txt                         # Host and container image information
SHA256SUMS                           # Integrity checks
```

### Restore to a new server

1. Provision compatible Docker and Docker Compose on an isolated fresh host. Use the same architecture and compatible Mailcow version/image versions (review metadata and the archived installation). Prevent unintended outbound mail, DNS changes and ACME requests during testing.
2. Review the archived installation and custom configuration, including mailcow.conf, docker-compose.yml, overrides, data/conf, certificates, and any external mounts. Keep credentials and key files private.
3. Install Mailcow on the new server as usual; copy reviewed source settings into the new installation before initialization. Preserve existing source MAILDIR_SUB behavior and MariaDB compatibility. Do not blindly overwrite a live installation or Docker volumes.
4. Initialize and start Mailcow on the **isolated** target, then run its built-in restore helper. Transfer the decrypted recovery folder securely to the target, preserving its name; this example assumes the parent is /root/mailcow-recovery/mailcow-data.

```bash
# Isolated recovery server ONLY; after compatible installation and configuration.
cd /opt/mailcow-dockerized
sudo docker compose up -d
sudo docker compose ps

sudo env MAILCOW_BACKUP_LOCATION=/root/mailcow-recovery/mailcow-data \
  THREADS=2 \
  ./helper-scripts/backup_and_restore.sh restore
```

5. Select the timestamped recovery folder and all required components in the interactive helper. Follow its prompts; database recovery may stop or restart containers on the target.
6. Verify container health, mailbox contents, user authentication, domains, DKIM, filtering, SOGo/calendars, and controlled send/receive tests. Inspect and restore any separately managed application files/volumes.
7. Only proceed with production cutover after a successful recovery exercise and approved DNS/network changes.

```bash
# Isolated recovery server:
cd /opt/mailcow-dockerized
sudo docker compose ps
sudo docker compose logs --tail=100 mysql-mailcow
sudo docker compose logs --tail=100 dovecot-mailcow
sudo docker compose logs --tail=100 postfix-mailcow
```

Securely dispose of plaintext recovery files when no longer needed. Never publish mailcow.conf, private GPG material or actual access keys.

## 12. Limitations / pending checks

- Manual end-to-end backup and HTTP 200 upload verified; final scheduled activation, compliance metadata and actual restore must be confirmed.
- Backup is not a full VM snapshot or simultaneous point-in-time snapshot of every container/volume. The official helper covers six core components; the installation archive supplements it. External volumes, OS/firewall settings, DNS, registry access and infrastructure configuration are outside this script unless separately captured.
- GPG protects content confidentiality; HTTP still exposes transport metadata and does not authenticate the server. TLS intentionally deferred to avoid modifying production MinIO.
- Object Lock protects locked object versions, not the underlying storage or availability. The upload key can still create additional versions and new objects.
- No automatic remote cleanup or failure alerts. Seven-day locks prevent a strict five-daily-backup limit; expiry does not remove objects. Monitor space and failed local packages.
- No multipart upload; conservative single-PUT cap is 4 GiB. Monitor growth. Local space must accommodate intermediate files plus encrypted package and upload copy.
- Official helper/image format is version-dependent; test after Mailcow updates. The helper may fetch a newer backup image.
- Normal traps remove plaintext temporary files, but crashes/SIGKILL can leave leftovers; inspect private directories. Ordinary removal is not guaranteed secure erasure.
- Checksums and GPG encryption are not source signatures. Use trusted recovery credentials, known-good versions and journal hashes after compromise.

### References

- [Mailcow backup](https://docs.mailcow.email/backup_restore/b_n_r-backup/)
- [Mailcow restore](https://docs.mailcow.email/backup_restore/b_n_r-restore/)
- [Mailcow migration](https://docs.mailcow.email/maintenance/migration/)
- [Docker Engine permissions](https://docs.docker.com/engine/install/linux-postinstall/)
