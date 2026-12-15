# PostgreSQL Configuration and Performance Tuning

## Configuration backup

```sh
# Store backups outside the cluster discovery directory
sudo install -d -m 700 /root/postgresql-config-backups
```
```sh
sudo cp -a /etc/postgresql/18/main /root/postgresql-config-backups/main-$(date +%F-%H%M%S)
```

## Base configuration

`/etc/postgresql/18/main/postgresql.conf`:

```ini
listen_addresses = '127.0.0.1'
include_dir = 'conf.d'
```

## Production tuning

`/etc/postgresql/18/main/conf.d/99-production.conf`:

```ini
# Shared host: PostgreSQL + Docker + Backend
# 8 vCPU / 16 GB RAM

# Connections
max_connections = 100

# Memory
shared_buffers = 2GB
effective_cache_size = 6GB
work_mem = 4MB
maintenance_work_mem = 256MB
autovacuum_work_mem = 128MB
huge_pages = try

# WAL and checkpoints
wal_buffers = 16MB
min_wal_size = 512MB
max_wal_size = 2GB
checkpoint_timeout = 15min
checkpoint_completion_target = 0.9

# Parallel processing
max_worker_processes = 8
max_parallel_workers = 4
max_parallel_workers_per_gather = 2
max_parallel_maintenance_workers = 2

# Durability
fsync = on
synchronous_commit = on
full_page_writes = on

# Autovacuum
autovacuum = on

# Logging
log_min_duration_statement = 1000
log_checkpoints = on
log_lock_waits = on
log_temp_files = 10240
log_autovacuum_min_duration = 1000

# Statistics
track_io_timing = on
track_wal_io_timing = on

# Security
password_encryption = 'scram-sha-256'
ssl = on
```

## Apply and verify

```sh
sudo chown postgres:postgres /etc/postgresql/18/main/conf.d/99-production.conf
```

```sh
sudo chmod 640 /etc/postgresql/18/main/conf.d/99-production.conf
```

```sh
# Restart during a maintenance window
sudo systemctl restart postgresql@18-main
```
```sh
sudo pg_lsclusters
```
```sh
sudo -u postgres pg_isready -U postgres -d postgres
```
```sh
sudo -u postgres psql -c "SELECT sourcefile, name, error FROM pg_file_settings WHERE error IS NOT NULL;"
```
```sh
sudo -u postgres psql -c 'SHOW shared_buffers; SHOW wal_buffers; SHOW effective_cache_size;'
```
```sh
psql -h 127.0.0.1 -U app_user -d app_db -W -c 'SELECT current_user, current_database();'
```

## Authentication and time synchronization

- PostgreSQL listens on loopback only; local TCP authentication uses SCRAM-SHA-256.
- Local administrative access uses peer authentication.
- `pg_hba.conf` still contains duplicate rules and an existing `10.10.0.20/32` rule; review before enabling remote access.
- Chrony active, UTC timezone, clock synchronized; VMware periodic time synchronization disabled.
- Configuration validation returned zero errors; all ten checked tuning values were applied.
- Initial tuning is not workload-tested. Firewall, Docker connectivity, backup/PITR, restore testing and monitoring remain pending.
