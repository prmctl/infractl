# PostgreSQL Storage and LVM Migration

## Disk layout

| Device | Capacity | Purpose |
|---|---:|---|
| `/dev/sda` | 120 GiB | Ubuntu: /boot, root and /var |
| `/dev/sdb` | 50 GiB | Dedicated PostgreSQL disk |

## Provision storage

```sh
# Verify the new disk is empty; never run provisioning on an existing data disk
lsblk -f
```
```sh
sudo wipefs -n /dev/sdb
```

Create LVM storage and retain 10% free capacity

```sh
sudo pvcreate /dev/sdb
```
```sh
sudo vgcreate vg-postgresql /dev/sdb
```
```sh
sudo lvcreate -l 90%FREE -n lv-data vg-postgresql
```
```sh
sudo mkfs.ext4 -m 1 -L pgdata /dev/vg-postgresql/lv-data
```

## Migrate data
Mount the new filesystem and stop the database
```sh
sudo mkdir -p /mnt/pgdata
```
```sh
sudo mount /dev/vg-postgresql/lv-data /mnt/pgdata
```
```sh
sudo systemctl stop postgresql@18-main
```

Copy and verify data; verification should produce no output

```sh
sudo rsync -aHAX --numeric-ids /var/lib/postgresql/ /mnt/pgdata/
```
```sh
sudo rsync -aHAXnc --numeric-ids /var/lib/postgresql/ /mnt/pgdata/
```

Preserve the original directory
```sh
sudo umount /mnt/pgdata
```
```sh
sudo mv /var/lib/postgresql /var/lib/postgresql.old
```
```sh
sudo mkdir /var/lib/postgresql
```
```sh
sudo cp -a /etc/fstab /etc/fstab.backup-$(date +%F-%H%M%S)
```
```sh
sudo blkid /dev/vg-postgresql/lv-data
```

Add to `/etc/fstab` (use the actual filesystem UUID):

```fstab
UUID=4b56bb41-992d-475b-85cf-e7517a7267e3 /var/lib/postgresql ext4 defaults,noatime 0 2
```

```sh
sudo systemctl daemon-reload
```
```sh
sudo findmnt --verify
```
```sh
sudo mount /var/lib/postgresql
```
```sh
sudo chown postgres:postgres /var/lib/postgresql
```
```sh
sudo chmod 755 /var/lib/postgresql
```
```sh
sudo chmod 700 /var/lib/postgresql/18/main
```

## Mount dependency

Create `/etc/systemd/system/postgresql@18-main.service.d/storage.conf` using `sudo systemctl edit postgresql@18-main` or create the named file directly:

```ini
[Unit]
RequiresMountsFor=/var/lib/postgresql
ConditionPathIsMountPoint=/var/lib/postgresql
```

```sh
sudo systemctl daemon-reload
```
```sh
sudo systemctl start postgresql@18-main
```
```sh
findmnt /var/lib/postgresql
```
```sh
df -hT /var/lib/postgresql
```
```sh
sudo pg_lsclusters
```
```sh
sudo -u postgres pg_isready -U postgres -d postgres
```

Result: 45 GiB LV, approximately 44 GiB filesystem, 5 GiB VG reserve. Mount and database connectivity verified after reboot.

Keep `/var/lib/postgresql.old` until a separate backup and restore are verified. It is not a current database backup.
