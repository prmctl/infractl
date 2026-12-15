# PostgreSQL Installation

## Environment

- Ubuntu 26.04.1 LTS, VMware ESXi
- 8 vCPU, 16 GB RAM
- PostgreSQL 18.7, cluster `18/main`, port `5432`

## Installation

```sh
# Install PostgreSQL from Ubuntu repositories
sudo apt update
```

```sh
sudo apt install -y postgresql postgresql-contrib
```

```sh
sudo systemctl enable --now postgresql
```

```sh
sudo pg_lsclusters
```

## Database and application role

```sh
sudo -u postgres psql
```

```sql
-- Create an unprivileged application role
CREATE ROLE app_user LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE DATABASE app_db OWNER app_user;
REVOKE CONNECT ON DATABASE app_db FROM PUBLIC;
GRANT CONNECT ON DATABASE app_db TO app_user;
\password app_user
\q
```

## Verification

```sh
sudo -u postgres pg_isready -U postgres -d postgres
```

```sql
psql -h 127.0.0.1 -U app_user -d app_db -W -c 'SELECT current_database(), current_user, now();'
```

Result: cluster online, application authentication successful, UTF-8, UTC, data checksums enabled.
