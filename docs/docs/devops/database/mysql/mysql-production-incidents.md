# MySQL Production Incidents — Experience & Lab Runbook

Companion to `mysql-troubleshooting.md`. English comments and commands for on-call practice.

**Scope:** Incident 01 includes a real incident observed on Channel-Main. All other entries are realistic production failure patterns, not claims of personally witnessed or independently sourced incidents. Practice only on disposable instances with synthetic data. SQL examples assume MySQL with the sys schema; MySQL 5.7 uses `SHOW SLAVE STATUS` instead of `SHOW REPLICA STATUS`. Verify version and permissions first. Never execute destructive lab steps in production.

## Incident index

| ID | Scenario | Practice priority |
|---|---|---|
| 01 | Backup stuck on metadata lock | High |
| 02 | Concurrent DELETE jobs cause row-lock queues | High |
| 03 | Deadlocks under concurrent writes | High |
| 04 | Idle connection holds an open transaction | High |
| 05 | ALTER TABLE blocks application traffic | High |
| 06 | Missing index causes CPU spike | High |
| 07 | Connection exhaustion | High |
| 08 | Disk full from binary logs or backups | High |
| 09 | Replica lag | High |
| 10 | Replication stops on SQL error | High |
| 11 | MySQL killed by OOM | High |
| 12 | Long transaction prevents purge | High |
| 13 | Storage latency causes query slowdown | High |
| 14 | Backup uploaded but cannot be restored | High |
| 15 | Accidental DELETE or DROP | High |
| 16 | Authentication or privilege failure | Medium |
| 17 | Read-only server after failover | Medium |
| 18 | MySQL unavailable after restart | Medium |
| 19 | Temporary tables exhaust disk | Medium |
| 20 | Cron backup overlap | Medium |

## First-response commands

```bash
# Inspect host resources and service logs
uptime
free -h
df -h
df -i
sudo systemctl status mysql
sudo journalctl -u mysql -n 100 --no-pager
sudo journalctl -k -n 100 --no-pager
iostat -xz 1 5  # Requires sysstat
```

```sql
-- Identify version and active sessions
SELECT VERSION();
SHOW FULL PROCESSLIST;
```

## INC-01 — Backup stuck on metadata lock

**Symptoms:** Backup runs for hours; no new object in storage.

**Possible causes:** Concurrent DML, open transactions, explicit dump table locks.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW FULL PROCESSLIST;
SELECT * FROM sys.schema_table_lock_waits;
```

**Immediate mitigation:** Identify the blocker and coordinate a safe stop of the backup chain or offending job. Never allow a failed dump to be uploaded.

**Prevention:** Use transactional dumps for InnoDB, separate nontransactional tables, timeouts and exit-code checks.

**Lab exercise:** Hold an open transaction on a test table and request LOCK TABLES from another session.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

### Observed incident — 2026-12-09, Channel-Main

- Cron launched the backup at 00:01; mysqldump waited over nine hours for metadata locks on `lamasoo_service_go.hotel_pricings`.
- Concurrent Lamasoo DELETE operations were involved in row-lock waits. Netminder also showed a large lock count, but was not established as the backup blocker.
- Recreating Lamasoo was followed by zero reported row-lock waits, no reported metadata-lock waits, and MinIO upload progress of 84.5%.
- Final upload success and restore integrity were not observed in the supplied logs. The root cause of DELETE contention remains unverified.
- The original script did not check dump failure, used a `.tgz` suffix for raw SQL and attempted binlog purging after the dump. These require remediation.

## INC-02 — Concurrent DELETE jobs cause row-lock queues

**Symptoms:** DELETE requests time out; many LOCK WAIT transactions.

**Possible causes:** Overlapping jobs, large scans, inconsistent lock order.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM sys.innodb_lock_waits;
SELECT * FROM information_schema.INNODB_TRX;
```

**Immediate mitigation:** Pause the offending worker or reduce concurrency; verify the root blocker before terminating a connection.

**Prevention:** Review indexes and execution plans; batch deletes and implement bounded retries.

**Lab exercise:** Update the same test row from two sessions without committing the first.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-03 — Deadlocks under concurrent writes

**Symptoms:** Application reports error 1213; some transactions fail.

**Possible causes:** Transactions acquire locks in different orders.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW ENGINE INNODB STATUS\G
SHOW GLOBAL STATUS LIKE 'Innodb_deadlocks';
```

**Immediate mitigation:** Retry the entire failed transaction with bounded jitter; inspect the deadlock report.

**Prevention:** Use consistent lock ordering and short transactions.

**Lab exercise:** Update two test rows in opposite order from two sessions.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-04 — Idle connection holds an open transaction

**Symptoms:** Sleep connection blocks DDL or writes.

**Possible causes:** Application leaves a transaction uncommitted.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT t.*, p.COMMAND, p.INFO FROM information_schema.INNODB_TRX t LEFT JOIN information_schema.PROCESSLIST p ON p.ID=t.trx_mysql_thread_id;
```

**Immediate mitigation:** Ask the owner to commit or roll back; terminate only after impact assessment.

**Prevention:** Enforce transaction cleanup and pool hygiene.

**Lab exercise:** START TRANSACTION; update a test row, then leave the client idle.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-05 — ALTER TABLE blocks application traffic

**Symptoms:** Requests pile up during a deployment.

**Possible causes:** DDL waits for metadata locks or performs expensive table changes.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM sys.schema_table_lock_waits;
SHOW FULL PROCESSLIST;
```

**Immediate mitigation:** Coordinate cancellation of waiting DDL if safe; assess rollback and application impact.

**Prevention:** Test migration algorithms and lock requirements; use a controlled migration window.

**Lab exercise:** Hold a transaction open and request ALTER TABLE on the same lab table.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-06 — Missing index causes CPU spike

**Symptoms:** High CPU, slow queries, growing latency.

**Possible causes:** Full scans or inefficient joins.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW FULL PROCESSLIST;
SELECT * FROM sys.statement_analysis LIMIT 10;
SHOW INDEX FROM db_name.table_name;
```

**Immediate mitigation:** Throttle the expensive workload; inspect EXPLAIN for the actual query.

**Prevention:** Add tested indexes and monitor write overhead.

**Lab exercise:** Compare EXPLAIN before and after adding an index to a synthetic table.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-07 — Connection exhaustion

**Symptoms:** Error 1040: Too many connections.

**Possible causes:** Pool leak, excessive workers or slow queries.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW GLOBAL STATUS LIKE 'Threads_connected';
SHOW GLOBAL STATUS LIKE 'Max_used_connections';
SHOW VARIABLES LIKE 'max_connections';
```

**Immediate mitigation:** Reduce incoming concurrency and recover leaked connections; preserve admin access.

**Prevention:** Set pool limits, connection timeouts and capacity alerts.

**Lab exercise:** Use a small connection limit on an isolated instance and open multiple clients.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-08 — Disk full from binary logs or backups

**Symptoms:** Writes fail, backup fails, disk usage approaches 100%.

**Possible causes:** Retention failure or unexpectedly high write volume.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW BINARY LOGS;
SHOW VARIABLES LIKE 'datadir';
```

**Immediate mitigation:** Find the largest files; extend capacity or remove verified disposable artifacts. Never manually delete MySQL data or binlog files.

**Prevention:** Set retention based on replica and PITR requirements; alert on growth.

**Lab exercise:** Use a small disposable volume and generate test files, not production data.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-09 — Replica lag

**Symptoms:** Stale reads; replica falls behind source.

**Possible causes:** Heavy writes, slow replica storage, large transactions or replication errors.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW REPLICA STATUS\G
```

**Immediate mitigation:** Route freshness-sensitive reads to a healthy source if capacity permits; investigate replication errors.

**Prevention:** Monitor lag and GTID progress; optimize workload and replica capacity.

**Lab exercise:** Pause replication in an isolated topology, write test data, resume and observe catch-up.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-10 — Replication stops on SQL error

**Symptoms:** Replica SQL thread stops; data diverges.

**Possible causes:** Duplicate keys, missing rows or incompatible schema.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW REPLICA STATUS\G
```

**Immediate mitigation:** Capture the error and compare affected data; do not blindly skip transactions.

**Prevention:** Prevent direct replica writes; validate migrations and rebuild inconsistent replicas when needed.

**Lab exercise:** In a disposable topology, introduce a controlled conflicting row and observe the error.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-11 — MySQL killed by OOM

**Symptoms:** Connections drop; service restarts or fails.

**Possible causes:** Memory pressure from buffers, connections or other processes.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW VARIABLES LIKE 'innodb_buffer_pool_size';
SHOW GLOBAL STATUS LIKE 'Threads_running';
```

**Immediate mitigation:** Inspect kernel logs and memory pressure; reduce workload before restarting if necessary.

**Prevention:** Budget memory for global and per-session allocations; monitor container limits.

**Lab exercise:** Use a disposable container with a small memory limit and synthetic workload.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-12 — Long transaction prevents purge

**Symptoms:** History list grows; disk and latency increase.

**Possible causes:** Long-running snapshots or idle transactions.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW ENGINE INNODB STATUS\G
SELECT * FROM information_schema.INNODB_TRX ORDER BY trx_started;
```

**Immediate mitigation:** Identify the oldest transaction and coordinate its completion.

**Prevention:** Limit transaction lifetime and monitor history list length.

**Lab exercise:** Keep a repeatable-read snapshot open while another session updates test rows.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-13 — Storage latency causes query slowdown

**Symptoms:** High I/O wait, slow commits, low throughput.

**Possible causes:** Saturated disk, noisy neighbor or concurrent backup.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW ENGINE INNODB STATUS\G
SHOW GLOBAL STATUS LIKE 'Innodb_log_waits';
```

**Immediate mitigation:** Reduce competing I/O and inspect storage health.

**Prevention:** Provision sufficient IOPS and schedule heavy jobs appropriately.

**Lab exercise:** Run a bounded I/O workload on a disposable volume while measuring test query latency.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-14 — Backup uploaded but cannot be restored

**Symptoms:** Upload succeeds; restore fails or data is missing.

**Possible causes:** Unchecked dump exit status, truncation or wrong file selected.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW DATABASES;
```

**Immediate mitigation:** Preserve previous known-good backups and validate the new artifact on an isolated server.

**Prevention:** Use atomic output, checksums, explicit file paths and scheduled restore tests.

**Lab exercise:** Truncate a copy of a lab SQL dump and compare restore results with a valid dump.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-15 — Accidental DELETE or DROP

**Symptoms:** Application reports missing data.

**Possible causes:** Operator error or faulty deployment.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW BINARY LOGS;
SELECT NOW();
```

**Immediate mitigation:** Stop the offending writes, preserve logs and recover to a separate instance before reconciliation.

**Prevention:** Use least privilege, tested PITR and reviewed destructive changes.

**Lab exercise:** Delete synthetic rows in a lab with binlogs enabled and practice point-in-time recovery.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-16 — Authentication or privilege failure

**Symptoms:** Error 1045 or 1142 after deployment.

**Possible causes:** Wrong secret, host grant, authentication plugin or missing privilege.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT USER(), CURRENT_USER();
SHOW GRANTS;
```

**Immediate mitigation:** Verify the application identity and secret version; avoid broad emergency grants.

**Prevention:** Use managed secrets, scoped grants and tested rotation.

**Lab exercise:** Create a restricted lab account and attempt a disallowed operation.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-17 — Read-only server after failover

**Symptoms:** Writes fail with read-only error.

**Possible causes:** Application routes writes to a replica or failover is incomplete.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW GLOBAL VARIABLES LIKE '%read_only%';
SHOW REPLICA STATUS\G
```

**Immediate mitigation:** Verify topology and authoritative primary; correct routing rather than blindly disabling read-only.

**Prevention:** Automate topology checks and fencing; test failover.

**Lab exercise:** Point a test writer at a read-only replica.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-18 — MySQL unavailable after restart

**Symptoms:** Connection refused or socket missing.

**Possible causes:** Invalid configuration, permissions, disk pressure or crash recovery.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW VARIABLES LIKE 'log_error';
```

**Immediate mitigation:** If SQL is unavailable inspect systemd and error logs; allow crash recovery to complete.

**Prevention:** Validate configuration changes and rehearse recovery.

**Lab exercise:** Introduce an invalid config option on a disposable instance and inspect startup logs.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-19 — Temporary tables exhaust disk

**Symptoms:** Queries fail with table full errors; tmpdir grows.

**Possible causes:** Large sorts, joins or aggregations spill to disk.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW GLOBAL STATUS LIKE 'Created_tmp%';
SHOW VARIABLES LIKE 'tmpdir';
```

**Immediate mitigation:** Throttle expensive queries and verify temporary storage capacity.

**Prevention:** Optimize query plans and size temporary storage appropriately.

**Lab exercise:** Run a bounded large aggregation on synthetic data with small temp-table limits.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## INC-20 — Cron backup overlap

**Symptoms:** Multiple mysqldump processes; resource contention.

**Possible causes:** Previous run exceeds schedule interval; no mutual exclusion.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW FULL PROCESSLIST;
```

**Immediate mitigation:** Identify each backup chain and stop redundant jobs safely without publishing partial files.

**Prevention:** Use flock, timeout, unique artifacts and failure alerts.

**Lab exercise:** Schedule a harmless sleep job more frequently than its runtime and compare with flock.

**Recovery check:** Repeat the diagnostic commands, confirm the original symptom is gone, verify application health and check for recurrence.

## Incident review template

- Date / environment / incident ID:
- User impact and detection signal:
- Timeline (include timezone):
- Evidence and commands executed:
- Confirmed cause vs. hypotheses:
- Mitigation and side effects:
- Recovery verification:
- Prevention actions / owner / due date:
- Lab reproduction result:

## Production guardrails

Capture evidence before changes. Recheck connection IDs before KILL. A terminated connection may roll back for a long time. Never blindly restart MySQL, skip replication errors, purge binlogs, or run DDL during an incident. A zero lock-wait count is a point-in-time observation, not proof that no locks exist. Protect credentials and redact query data before sharing logs.
