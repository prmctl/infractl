# Runbook — Subfan Stage PostgreSQL Backup to MinIO

**Status:** Operational; first upload and object retention verified on 2026-12-26.  
**Schedule:** Daily at 03:00 Asia/Tehran (23:30 UTC on the preceding day).  
**Scope:** Full logical backup of seven application databases, global roles, password hashes, and PostgreSQL configuration.

## 1. Environment

| Component | Value |
|---|---|
| Source | `devops@192.168.1.4` (stage) |
| PostgreSQL | 18.7, native installation, port 5432 |
| PostgreSQL socket | `/var/run/postgresql` |
| Data directory | `/pgdata/18/main` |
| Config directory | `/etc/postgresql/18/main` |
| MinIO | `192.168.1.9`, API port 9000, console port 9001 |
| Destination | `http://192.168.1.9:9000/stage-backup/postgres/` |
| Linux / PostgreSQL backup account | `pgbackup` |
| MinIO user / policy / access-key name | `stage-backup-user` / `stage-backup-policy` / `stage-backup-key` |
| Encryption fingerprint | `C81D594A17E7844FD0AB64ECCDCCA754A41AF196` |
| Retention | Object Lock COMPLIANCE, 7 days |
| Databases | `rabin`, `rabin_core`, `rabin_notification`, `rabin_payment`, `rabin_sms`, `rabin_ticket`, `rabin_video_conference` |

No new packages, MinIO service restart, or MinIO server configuration changes are required. The commands below document initial provisioning; skip completed steps on the existing deployment. Never recreate the live bucket or overwrite existing credentials.

## 2. MinIO provisioning (console only)

Open `http://192.168.1.9:9001/` as an administrator.

1. **Buckets → Create Bucket**: name `stage-backup`, Private, Versioning ON, Object Locking ON, Retention ON, COMPLIANCE, 7 Days, Quota OFF.
2. **Policies → Create Policy**: name `stage-backup-policy`, paste the policy below.
3. **Identity → Users → Create User**: name `stage-backup-user`, strong random password; attach only `stage-backup-policy`. Do not attach broad group or admin permissions.
4. Open that user → **Service Accounts → Create**. Name the key `stage-backup-key`. Save the generated access key ID and secret securely. Do not use the admin's key.
5. Confirm the policy lists the correct user and the service account belongs to it.

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetBucketLocation"],
      "Resource": ["arn:aws:s3:::stage-backup"]
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:AbortMultipartUpload",
        "s3:ListMultipartUploadParts"
      ],
      "Resource": ["arn:aws:s3:::stage-backup/postgres/*"]
    }
  ]
}
```

Upload only; no GET, LIST or DELETE. Versioning preserves previous versions if an object is overwritten. Compliance protects locked versions until expiry, not the underlying storage disks.

## 3. Stage prerequisites and Linux account

Run on **Stage** unless stated otherwise.

```bash
curl -I http://192.168.1.9:9000/minio/health/live
curl --version
curl --help all | grep aws-sigv4
command -v pg_dump pg_restore pg_dumpall psql gpg tar gzip sha256sum flock systemctl
pg_lsclusters
pg_dump --version
sudo ss -lntp | grep 5432
```

Expected: MinIO HTTP 200; PostgreSQL 18 online; curl supports SigV4 (installed version 8.18.0).

```bash
sudo useradd --system --user-group --create-home \
  --home-dir /var/lib/pgbackup --shell /usr/sbin/nologin pgbackup
sudo passwd -l pgbackup
sudo chmod 700 /var/lib/pgbackup
id pgbackup

sudo install -d -o pgbackup -g pgbackup -m 700 \
  /var/lib/pgbackup/config /var/lib/pgbackup/backups \
  /var/lib/pgbackup/logs /var/lib/pgbackup/.gnupg
sudo install -d -o root -g pgbackup -m 750 /opt/pgbackup
sudo install -d -o root -g root -m 700 \
  /var/lib/pgbackup-private /var/lib/pgbackup-private/.gnupg

# Initial creation only; do not truncate an existing credentials file.
if ! sudo test -e /var/lib/pgbackup/config/minio.conf; then
    sudo install -o pgbackup -g pgbackup -m 600 \
      /dev/null /var/lib/pgbackup/config/minio.conf
fi
sudo vim /var/lib/pgbackup/config/minio.conf
```

File `/var/lib/pgbackup/config/minio.conf`:

```ini
aws-sigv4 = "aws:amz:us-east-1:s3"
user = "ACTUAL_ACCESS_KEY_ID:ACTUAL_SECRET_KEY"
```

```bash
sudo chmod 600 /var/lib/pgbackup/config/minio.conf
sudo ls -l /var/lib/pgbackup/config/minio.conf
```

Do not add pgbackup to sudo or docker groups. Keep actual credentials out of this runbook.

### Test MinIO permissions

```bash
sudo -u pgbackup bash <<'BASH'
set -eu
umask 077
FILE=/var/lib/pgbackup/backups/test.txt
URL="http://192.168.1.9:9000/stage-backup/postgres/test-$(date -u +%s).txt"
printf 'Stage backup test\n' > "$FILE"
C=(curl --config /var/lib/pgbackup/config/minio.conf -sS -o /dev/null -w '%{http_code}\n')
"${C[@]}" --upload-file "$FILE" "$URL"   # 200
"${C[@]}" --request DELETE "$URL"        # 403
"${C[@]}" "$URL"                         # 403
rm -f -- "$FILE"
BASH
```

Verify all three status codes. The test object is also locked for seven days.

## 4. PostgreSQL backup role

### Create role and grant connection

```bash
sudo -u postgres psql -X -v ON_ERROR_STOP=1 -d postgres <<'SQL'
CREATE ROLE pgbackup WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE
    NOREPLICATION NOBYPASSRLS NOINHERIT PASSWORD NULL;
ALTER ROLE pgbackup SET default_transaction_read_only = on;
GRANT CONNECT ON DATABASE rabin,rabin_core,rabin_notification,
    rabin_payment,rabin_sms,rabin_ticket,rabin_video_conference TO pgbackup;
SQL
```

### Configure local peer authentication

```bash
sudo cp -a /etc/postgresql/18/main/pg_hba.conf \
  /etc/postgresql/18/main/pg_hba.conf.bak
sudo vim /etc/postgresql/18/main/pg_hba.conf
```

Insert before the general `local all all scram-sha-256` and any other matching rules:

```conf
# Dedicated PostgreSQL backup account
local rabin,rabin_core,rabin_notification,rabin_payment,rabin_sms,rabin_ticket,rabin_video_conference pgbackup peer
local all pgbackup reject
host  all pgbackup all reject
```

```bash
sudo -u postgres psql -d postgres -c \
  "SELECT line_number,error FROM pg_hba_file_rules WHERE error IS NOT NULL;"
# Continue only if zero rows.
sudo -u postgres psql -d postgres -c "SELECT pg_reload_conf();"
```

### Grant read access

The seven databases use the public schema. Current and future objects created by the specified owners receive SELECT-only grants.

```bash
(
set -e
for DB in rabin rabin_core rabin_notification rabin_payment rabin_sms rabin_ticket rabin_video_conference; do
    OWNER=rabin
    if [ "$DB" = rabin ]; then OWNER=app_user; fi
    sudo -u postgres psql -X -v ON_ERROR_STOP=1 -v owner="$OWNER" -d "$DB" <<'SQL'
BEGIN;
GRANT USAGE ON SCHEMA public TO pgbackup;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO pgbackup;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO pgbackup;
ALTER DEFAULT PRIVILEGES FOR ROLE :"owner" IN SCHEMA public
    GRANT SELECT ON TABLES TO pgbackup;
ALTER DEFAULT PRIVILEGES FOR ROLE :"owner" IN SCHEMA public
    GRANT SELECT ON SEQUENCES TO pgbackup;
COMMIT;
SQL
done
)
```

### Test authentication and dump

```bash
for DB in rabin rabin_core rabin_notification rabin_payment rabin_sms rabin_ticket rabin_video_conference; do
    sudo -u pgbackup psql -X -w -h /var/run/postgresql -U pgbackup \
      -d "$DB" -c "SELECT current_user,current_database();"
done

# Both must be rejected:
sudo -u pgbackup psql -X -w -h /var/run/postgresql -U pgbackup -d postgres -c 'SELECT 1;'
sudo -u pgbackup psql -X -w -h 127.0.0.1 -U pgbackup -d rabin_core -c 'SELECT 1;'

sudo -u pgbackup bash <<'BASH'
set -e
umask 077
F=/var/lib/pgbackup/backups/rabin_core-test.dump
pg_dump -h /var/run/postgresql -U pgbackup -d rabin_core -w \
  --format=custom --compress=gzip:9 --blobs --file="$F"
pg_restore --list "$F" >/dev/null
pg_restore --file=/dev/null "$F"
rm -f -- "$F"
BASH
```

Observed: all seven databases dump successfully; current tables are owned by the expected roles, no RLS-enabled tables or large objects were found. Review grants when adding schemas, owners, RLS or large objects. PUBLIC privileges and read-only defaults are not a complete security boundary.

## 5. GPG encryption

### On a secure workstation ONLY

For new setups, generate the key on a trusted workstation (not Stage or MinIO):

```bash
gpg --full-generate-key
# RSA and RSA; 4096 bits; no expiry; name: subfan stage backup
# Use a strong passphrase.
gpg --list-keys --fingerprint
```

For the existing deployment, reuse the existing fingerprint and keys:

```bash
KEY=C81D594A17E7844FD0AB64ECCDCCA754A41AF196
umask 077
mkdir -p ~/subfan-backup-keys
chmod 700 ~/subfan-backup-keys
gpg --armor --export "$KEY" > ~/subfan-backup-keys/public.asc
gpg --armor --export-secret-keys "$KEY" > ~/subfan-backup-keys/private.asc
gpg --fingerprint "$KEY" > ~/subfan-backup-keys/fingerprint.txt
chmod 600 ~/subfan-backup-keys/*
scp ~/subfan-backup-keys/public.asc devops@192.168.1.4:/tmp/subfan-stage-backup-public.asc
```

Store two secure independent copies of the private key and passphrase. Never copy the private key to Stage or MinIO. If generating a replacement key, update the fingerprint in both scripts and retain the old private key for existing backups.

### On Stage

```bash
sudo install -o root -g pgbackup -m 640 \
  /tmp/subfan-stage-backup-public.asc /opt/pgbackup/public-key.asc
sudo -u pgbackup gpg --homedir /var/lib/pgbackup/.gnupg \
  --batch --import /opt/pgbackup/public-key.asc
sudo gpg --homedir /var/lib/pgbackup-private/.gnupg \
  --batch --import /opt/pgbackup/public-key.asc

sudo -u pgbackup gpg --homedir /var/lib/pgbackup/.gnupg --list-keys --fingerprint
sudo gpg --homedir /var/lib/pgbackup-private/.gnupg --list-keys --fingerprint
sudo -u pgbackup gpg --homedir /var/lib/pgbackup/.gnupg --list-secret-keys
sudo gpg --homedir /var/lib/pgbackup-private/.gnupg --list-secret-keys
```

Confirm both fingerprints match the workstation; both secret-key lists must be empty.

### Test encryption and recovery

```bash
# Stage
sudo -u pgbackup bash <<'BASH'
set -e
umask 077
printf 'Subfan Stage Backup Encryption Test\n' | gpg \
  --homedir /var/lib/pgbackup/.gnupg --batch --trust-model always \
  --recipient C81D594A17E7844FD0AB64ECCDCCA754A41AF196 \
  --encrypt --output /var/lib/pgbackup/backups/encryption-test.gpg
BASH
sudo -u pgbackup gpg --homedir /var/lib/pgbackup/.gnupg --batch \
  --decrypt /var/lib/pgbackup/backups/encryption-test.gpg
# Expected failure: No secret key.
sudo install -o devops -g "$(id -gn devops)" -m 600 \
  /var/lib/pgbackup/backups/encryption-test.gpg /home/devops/encryption-test.gpg
```

```bash
# Secure workstation
scp devops@192.168.1.4:/home/devops/encryption-test.gpg ~/
gpg --decrypt ~/encryption-test.gpg
# Expected: Subfan Stage Backup Encryption Test
```

```bash
# Stage: remove test files
sudo -u pgbackup rm -f /var/lib/pgbackup/backups/encryption-test.gpg
rm -f /home/devops/encryption-test.gpg
```

## 6. Backup scripts

### /opt/pgbackup/dump-databases.sh

```bash
sudo tee /opt/pgbackup/dump-databases.sh >/dev/null <<'SCRIPT'
#!/bin/bash
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin
export LC_ALL=C

KEY="C81D594A17E7844FD0AB64ECCDCCA754A41AF196"
GPG_HOME="/var/lib/pgbackup/.gnupg"
WORK="$(mktemp -d /var/lib/pgbackup/backups/run.XXXXXXXX)"
trap 'rm -rf -- "$WORK"' EXIT

DATABASES=(
    rabin
    rabin_core
    rabin_notification
    rabin_payment
    rabin_sms
    rabin_ticket
    rabin_video_conference
)

for DB in "${DATABASES[@]}"; do
    echo "Backing up: $DB" >&2
    pg_dump \
        --host=/var/run/postgresql \
        --username=pgbackup \
        --dbname="$DB" \
        --no-password \
        --format=custom \
        --compress=gzip:9 \
        --blobs \
        --file="$WORK/$DB.dump"
    pg_restore --list "$WORK/$DB.dump" >/dev/null
    pg_restore --file=/dev/null "$WORK/$DB.dump"
    echo "Backup verified: $DB" >&2
done

cd "$WORK"
sha256sum -- *.dump > SHA256SUMS
sha256sum -c SHA256SUMS >&2

tar -cf - -- *.dump SHA256SUMS |
    gpg --homedir "$GPG_HOME" --batch --trust-model always \
        --recipient "$KEY" --encrypt --output -

echo "Database backup completed" >&2
SCRIPT
sudo chown root:pgbackup /opt/pgbackup/dump-databases.sh
sudo chmod 750 /opt/pgbackup/dump-databases.sh
```

### /opt/pgbackup/backup.sh

Root orchestrates the job; database dumps and uploads run as pgbackup. Globals run as postgres and are encrypted in a pipeline. The final package remains local if upload fails.

```bash
sudo tee /opt/pgbackup/backup.sh >/dev/null <<'SCRIPT'
#!/bin/bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C

PRIVATE_DIR="/var/lib/pgbackup-private"
KEY="C81D594A17E7844FD0AB64ECCDCCA754A41AF196"
GPG_HOME="$PRIVATE_DIR/.gnupg"
MINIO_URL="http://192.168.1.9:9000"
BUCKET="stage-backup"
PREFIX="postgres"

STAMP="$(date -u +%Y-%m-%dT%H-%M-%SZ)"
BACKUP_NAME="stage-postgres-$STAMP.tar"

log() {
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $*"
}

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

encrypt() {
    gpg --homedir "$GPG_HOME" --batch --trust-model always \
        --recipient "$KEY" --encrypt --output "$1"
}

log "========== BACKUP STARTED =========="

log "Backing up databases"
runuser -u pgbackup -- /opt/pgbackup/dump-databases.sh \
    > "$WORK/databases.tar.gpg"

log "Backing up PostgreSQL globals"
runuser -u postgres -- pg_dumpall \
    --globals-only --no-password \
    --host=/var/run/postgresql --username=postgres |
    encrypt "$WORK/globals.sql.gpg"

log "Backing up PostgreSQL configuration"
tar -czf - -C / \
    etc/postgresql/18/main \
    pgdata/18/main/postgresql.auto.conf |
    encrypt "$WORK/postgresql-config.tar.gz.gpg"

cd "$WORK"
test -s databases.tar.gpg
test -s globals.sql.gpg
test -s postgresql-config.tar.gz.gpg

sha256sum -- *.gpg > SHA256SUMS
sha256sum -c SHA256SUMS

log "Creating final backup package"
PACKAGE="$PRIVATE_DIR/$BACKUP_NAME"
tar -cf "$WORK/$BACKUP_NAME" \
    databases.tar.gpg globals.sql.gpg \
    postgresql-config.tar.gz.gpg SHA256SUMS
mv -- "$WORK/$BACKUP_NAME" "$PACKAGE"
tar -tf "$PACKAGE"
sha256sum "$PACKAGE"
log "Backup size: $(du -h "$PACKAGE" | cut -f1)"

log "Uploading to MinIO"
runuser -u pgbackup -- bash -c '
    set -euo pipefail
    umask 077
    TMP="$(mktemp /var/lib/pgbackup/backups/upload.XXXXXXXX)"
    trap '\''rm -f -- "$TMP"'\'' EXIT
    cat > "$TMP"
    HTTP_CODE="$(curl \
        --config /var/lib/pgbackup/config/minio.conf \
        --fail-with-body --silent --show-error \
        --connect-timeout 15 --max-time 1800 \
        --retry 3 --retry-delay 5 \
        --upload-file "$TMP" --output /dev/null \
        --write-out "%{http_code}" "$1")"
    echo "MinIO HTTP status: $HTTP_CODE"
    test "$HTTP_CODE" = "200"
' _ "$MINIO_URL/$BUCKET/$PREFIX/$BACKUP_NAME" < "$PACKAGE"

log "Upload completed successfully"
rm -f -- "$PACKAGE"
log "Local temporary backup removed"
log "Remote object: $BUCKET/$PREFIX/$BACKUP_NAME"
log "========== BACKUP SUCCESS =========="
SCRIPT
sudo chown root:root /opt/pgbackup/backup.sh
sudo chmod 700 /opt/pgbackup/backup.sh
sudo bash -n /opt/pgbackup/dump-databases.sh
sudo bash -n /opt/pgbackup/backup.sh
```

## 7. Systemd service and timer

### /etc/systemd/system/pgbackup.service

```bash
sudo tee /etc/systemd/system/pgbackup.service >/dev/null <<'EOF'
[Unit]
Description=Subfan Stage PostgreSQL Full Encrypted Backup
Wants=network-online.target
After=network-online.target postgresql.service

[Service]
Type=oneshot
User=root
Group=root
ExecStart=/opt/pgbackup/backup.sh

UMask=0077
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7

PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/pgbackup
ReadWritePaths=/var/lib/pgbackup-private

TimeoutStartSec=2h
StandardOutput=journal
StandardError=journal
EOF
```

### /etc/systemd/system/pgbackup.timer

```bash
sudo tee /etc/systemd/system/pgbackup.timer >/dev/null <<'EOF'
[Unit]
Description=Daily Subfan Stage PostgreSQL Backup

[Timer]
OnCalendar=*-*-* 03:00:00 Asia/Tehran
Persistent=true
AccuracySec=1s
RandomizedDelaySec=0
Unit=pgbackup.service

[Install]
WantedBy=timers.target
EOF
```

### Validate, test, enable

```bash
sudo systemctl daemon-reload
sudo systemd-analyze verify /etc/systemd/system/pgbackup.service /etc/systemd/system/pgbackup.timer
systemd-analyze calendar '*-*-* 03:00:00 Asia/Tehran'

# Manual end-to-end backup
sudo systemctl start pgbackup.service
sudo systemctl status pgbackup.service --no-pager
sudo journalctl -u pgbackup.service -n 150 --no-pager

# Only after successful upload:
sudo systemctl enable --now pgbackup.timer
sudo systemctl list-timers pgbackup.timer --all
sudo systemctl status pgbackup.timer --no-pager
```

Expected log: `MinIO HTTP status: 200`, `BACKUP SUCCESS`. A successful oneshot service returns to inactive; the timer remains active. Persistent=true triggers a missed run after the server returns.

## 8. Validate MinIO object

In the existing MinIO Console → Object Browser → stage-backup → postgres:

- Confirm a new `stage-postgres-<UTC timestamp>.tar` exists.
- Confirm object metadata contains `X-Amz-Object-Lock-Mode: COMPLIANCE` and retain-until date seven days after creation.
- Verify every day that the expected new object exists. The Stage upload-only key cannot download or stat the object.

Observed first production object:

```text
stage-backup/postgres/stage-postgres-2026-12-26T11-17-07Z.tar
Size: 350.0 KiB
Versions: 1
Retention: COMPLIANCE
Retain until: 2027-01-02T11:17:13.280Z
Legal Hold: Off
```

Each TAR contains:

```text
databases.tar.gpg              # Seven compressed custom dumps + internal SHA256SUMS
globals.sql.gpg                # Global roles, memberships, password hashes, tablespaces
postgresql-config.tar.gz.gpg   # /etc/postgresql/18/main + postgresql.auto.conf
SHA256SUMS                     # Checksums of the three encrypted files
```

## 9. Operations and troubleshooting

```bash
sudo systemctl start pgbackup.service                 # Manual backup
sudo systemctl list-timers pgbackup.timer --all       # Next run
sudo systemctl is-enabled pgbackup.timer
sudo journalctl -u pgbackup.service -n 100 --no-pager
sudo journalctl -u pgbackup.service --since today --no-pager
sudo systemctl disable --now pgbackup.timer           # Pause future runs
sudo systemctl enable --now pgbackup.timer            # Resume
sudo ls -lh /var/lib/pgbackup-private/                # Failed upload packages
sudo df -h /var/lib/pgbackup
```

| Symptom | Action |
|---|---|
| PostgreSQL permission denied | Check peer rule order, database grants, new object owners and schemas. |
| MinIO 403 on PUT | Check actual key ID, secret, policy, bucket and object prefix. |
| MinIO signature error | Check clock synchronization, credentials and S3 region. |
| Upload failure | Encrypted TAR is retained in /var/lib/pgbackup-private; check network, then retry. |
| GPG error | Check public key fingerprint and encryption subkey. Never import private key onto Stage. |
| No daily object | Inspect timer, journal, disk space and MinIO connectivity. |

Retry an existing encrypted package without generating another dump (replace filename with the exact failed package basename):

```bash
FILE=stage-postgres-YYYY-MM-DDTHH-MM-SSZ.tar
sudo bash -s -- "$FILE" <<'BASH'
set -euo pipefail
FILE="$1"
[[ "$FILE" =~ ^stage-postgres-[0-9T:-]+Z\.tar$ ]]
runuser -u pgbackup -- bash -c '
    set -euo pipefail
    umask 077
    TMP="$(mktemp /var/lib/pgbackup/backups/upload.XXXXXXXX)"
    trap '\''rm -f -- "$TMP"'\'' EXIT
    cat > "$TMP"
    CODE="$(curl --config /var/lib/pgbackup/config/minio.conf \
      --fail-with-body --silent --show-error --connect-timeout 15 \
      --max-time 1800 --upload-file "$TMP" --output /dev/null \
      --write-out "%{http_code}" "$1")"
    echo "HTTP $CODE"
    test "$CODE" = 200
' _ "http://192.168.1.9:9000/stage-backup/postgres/$FILE" \
  < "/var/lib/pgbackup-private/$FILE"
BASH
```

Confirm the object in MinIO before manually removing the retained local package. Re-uploading the same name can create another locked version.

## 10. Recovery / restore procedure

**Use an isolated PostgreSQL 18 recovery server, never the existing Stage cluster.** The following procedure is documented but a real database restore has not yet been executed.

1. Download a known-good object/version via the MinIO Console using authorized recovery credentials on the trusted recovery workstation.
2. Compare the package SHA256 against the original backup journal if available.
3. Import the private key on the recovery workstation if not already present:

```bash
gpg --import /secure/path/private.asc
gpg --list-secret-keys --fingerprint
```

4. Verify and decrypt the package in a private directory:

```bash
# Set to the actual downloaded file.
PACKAGE="$HOME/Downloads/stage-postgres-2026-12-26T11-17-07Z.tar"
umask 077
WORK="$(mktemp -d "$HOME/pg-restore.XXXXXXXX")"
cd "$WORK"
sha256sum "$PACKAGE"
tar -tf "$PACKAGE"
tar -xf "$PACKAGE"
sha256sum -c SHA256SUMS

gpg --output databases.tar --decrypt databases.tar.gpg
gpg --output globals.sql --decrypt globals.sql.gpg
gpg --output postgresql-config.tar.gz --decrypt postgresql-config.tar.gz.gpg
mkdir databases config-review
tar -xf databases.tar -C databases
(cd databases && sha256sum -c SHA256SUMS)
gzip -t postgresql-config.tar.gz
tar -xzf postgresql-config.tar.gz -C config-review
test -s globals.sql
```

5. Prepare a fresh PostgreSQL 18 cluster with an administrative bootstrap role not present in the dump (e.g. `restore_admin`), compatible extensions and locales. Source extensions: plpgsql, pgcrypto, btree_gist, pg_stat_statements. Locales: C.UTF-8, en_US.UTF-8. Review the decrypted configuration; do not replace live configuration or data directories blindly.
6. Restore globals first, then all seven databases with ownership and ACLs intact. Use a private socket on the isolated recovery instance, with authentication configured for the restore administrator:

```bash
# Run from the extracted WORK directory on the isolated recovery system.
# Set actual recovery socket and port. Example values:
export PGHOST=/path/to/recovery/socket PGPORT=55432 PGUSER=restore_admin
psql -X -d postgres -c 'SELECT current_user, version();'
# Confirm this is the isolated, empty recovery cluster before continuing.

(
set -e
psql -X -v ON_ERROR_STOP=1 -d postgres -f globals.sql
for DB in rabin rabin_core rabin_notification rabin_payment rabin_sms rabin_ticket rabin_video_conference; do
    pg_restore --exit-on-error --create --dbname=postgres "databases/$DB.dump"
done
)
```

If the destination already contains a role from globals (including postgres), resolve the conflict explicitly before running the restore; never ignore all SQL errors. Use a fresh cluster for repeat testing.

7. Check restored database names, owners, extensions, table counts, application access, sequences, and representative application queries:

```bash
psql -X -d postgres -c '\l'
for DB in rabin rabin_core rabin_notification rabin_payment rabin_sms rabin_ticket rabin_video_conference; do
    psql -X -d "$DB" -c "SELECT current_database(), count(*) FROM pg_tables WHERE schemaname='public';"
    psql -X -d "$DB" -c "SELECT extname, extversion FROM pg_extension;"
done
```

8. Test the application against the isolated restore. Apply reviewed server settings (including `shared_preload_libraries = 'pg_stat_statements'`) and recreate required OS accounts, authentication and service configurations separately.
9. Securely dispose of plaintext recovery files when no longer needed; never share globals.sql or private key material.

## 11. Known limitations / follow-up

- Actual automated backup/upload and seven-day compliance retention were verified; GPG decryption and SHA256 checks were verified on an earlier full test package. Actual PostgreSQL restore remains pending.
- Logical backups are per-database snapshots, not a simultaneous cluster snapshot or PITR solution. PostgreSQL system databases, OS and application files are outside scope.
- HTTP is retained intentionally to avoid changing production MinIO. GPG protects payload confidentiality, but HTTP does not authenticate the server or protect transport metadata. Restrict network access; plan TLS separately.
- No automatic remote deletion. Seven-day locks preclude a strict five-daily-backup limit; expiry only unlocks versions. Retention cleanup must use a separate trusted identity, never the Stage key. Do not delete based only on the count of uploaded objects.
- No failure alerting configured. Monitor journal and daily objects. Failed upload packages may accumulate locally; monitor disk usage.
- Upload success is based on HTTP 200; the upload-only key cannot verify the stored object by reading it. Periodically download and restore using independent recovery credentials.
- No digital signature is produced by GPG encryption or the bundled checksums; use trusted object/version history and original journal hashes when evaluating backups after compromise.

### References

- PostgreSQL 18: [pg_dumpall](https://www.postgresql.org/docs/18/app-pg-dumpall.html), [pg_restore](https://www.postgresql.org/docs/18/app-pgrestore.html), [SQL dump and restore](https://www.postgresql.org/docs/18/backup-dump.html)
- curl: [AWS SigV4 and upload options](https://curl.se/docs/manpage.html)
