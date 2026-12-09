# MySQL Troubleshooting Cheat Sheet

A practical DevOps runbook for MySQL production troubleshooting.

> Examples target MySQL 5.7/8.0. Some views, columns and replication commands vary by version. Replace example database names, table names and connection IDs before use. Run SQL blocks inside the MySQL client. Diagnostic queries are read-only but may still consume resources or wait for locks.

## 1. Basic Commands

Connect to MySQL.
```bash
mysql -u root -p
```

Execute a query directly from the shell.
```bash
mysql -u root -p -e "SHOW FULL PROCESSLIST;"
```

Check server version and uptime.
```sql
SELECT VERSION(), @@hostname, @@port;
SHOW GLOBAL STATUS LIKE 'Uptime';
```

List databases and tables.
```sql
SHOW DATABASES;
SHOW TABLES FROM db_name;
```

## 2. Process List

List all connections and active queries.
```sql
SHOW FULL PROCESSLIST;
```

Sort connections by time in their current state.
```sql
SELECT ID, USER, HOST, DB, COMMAND, TIME, STATE, INFO
FROM information_schema.PROCESSLIST
ORDER BY TIME DESC;
```

Inspect specific connections (replace numeric IDs).
```sql
SELECT ID, USER, HOST, DB, TIME, STATE, INFO
FROM information_schema.PROCESSLIST
WHERE ID IN (12345, 12346);
```

Find long-running active commands.
```sql
SELECT ID, USER, DB, TIME, STATE, INFO
FROM information_schema.PROCESSLIST
WHERE COMMAND <> 'Sleep' AND TIME > 60
ORDER BY TIME DESC;
```

Inspect connections belonging to a service.
```sql
SELECT ID, USER, HOST, DB, COMMAND, TIME, STATE, INFO
FROM information_schema.PROCESSLIST
WHERE USER = 'service_user';
```

Count connections by user and command.
```sql
SELECT USER, COMMAND, COUNT(*) AS total
FROM information_schema.PROCESSLIST
GROUP BY USER, COMMAND
ORDER BY total DESC;
```

## 3. Metadata Locks (MDL)

List metadata lock waits.
```sql
SELECT * FROM sys.schema_table_lock_waits;
```

Inspect metadata lock waits for a specific table.
```sql
SELECT * FROM sys.schema_table_lock_waits
WHERE object_schema = 'db_name'
AND object_name = 'table_name';
```

Find blockers of a specific connection.
```sql
SELECT object_schema, object_name, waiting_pid,
       blocking_pid, blocking_account
FROM sys.schema_table_lock_waits
WHERE waiting_pid = 12345;
```

Count reported metadata lock wait relationships.
```sql
SELECT COUNT(*) AS metadata_lock_waits
FROM sys.schema_table_lock_waits
WHERE object_schema = 'db_name'
AND object_name = 'table_name';
```

Inspect granted and pending metadata locks directly.
```sql
SELECT m.OBJECT_SCHEMA, m.OBJECT_NAME, m.LOCK_TYPE,
       m.LOCK_DURATION, m.LOCK_STATUS, t.PROCESSLIST_ID
FROM performance_schema.metadata_locks m
LEFT JOIN performance_schema.threads t
  ON m.OWNER_THREAD_ID = t.THREAD_ID
WHERE m.OBJECT_SCHEMA = 'db_name'
AND m.OBJECT_NAME = 'table_name';
```

Check whether metadata lock instrumentation is enabled.
```sql
SELECT NAME, ENABLED, TIMED
FROM performance_schema.setup_instruments
WHERE NAME = 'wait/lock/metadata/sql/mdl';
```

> Zero waits does not mean zero locks. Empty results may also reflect disabled instrumentation. A blocker reported by the sys view is not necessarily the root blocker.

## 4. InnoDB Row Locks

List all InnoDB lock waits.
```sql
SELECT * FROM sys.innodb_lock_waits;
```

Inspect row lock waits for a specific table.
```sql
SELECT waiting_pid, blocking_pid, wait_age,
       locked_table, waiting_query
FROM sys.innodb_lock_waits
WHERE locked_table LIKE '%table_name%';
```

Count distinct waiting connections for a table.
```sql
SELECT COUNT(DISTINCT waiting_pid) AS row_lock_waits
FROM sys.innodb_lock_waits
WHERE locked_table LIKE '%table_name%';
```

Rank blocking connections by number of distinct waiters.
```sql
SELECT blocking_pid, blocking_query, locked_table,
       COUNT(DISTINCT waiting_pid) AS waiting_connections
FROM sys.innodb_lock_waits
GROUP BY blocking_pid, blocking_query, locked_table
ORDER BY waiting_connections DESC;
```

Find candidate root blockers that are not themselves waiting on an InnoDB lock.
```sql
SELECT DISTINCT w.blocking_pid, w.blocking_query, w.locked_table
FROM sys.innodb_lock_waits w
WHERE NOT EXISTS (
    SELECT 1 FROM sys.innodb_lock_waits x
    WHERE x.waiting_pid = w.blocking_pid
);
```

Inspect InnoDB diagnostics and the latest detected deadlock.
```sql
SHOW ENGINE INNODB STATUS\G
```

Check lock wait timeout settings.
```sql
SHOW VARIABLES WHERE Variable_name IN
('innodb_lock_wait_timeout', 'lock_wait_timeout');
```

> A connection can block other transactions while waiting itself. Row-lock waits and metadata-lock waits are different mechanisms. Table-name substring filters may match multiple schemas; inspect the returned table names.

## 5. Active Transactions

List transactions from oldest to newest.
```sql
SELECT trx_mysql_thread_id, trx_started,
       TIMESTAMPDIFF(SECOND, trx_started, NOW()) AS age_seconds,
       trx_state, trx_rows_locked, trx_rows_modified
FROM information_schema.INNODB_TRX
ORDER BY trx_started ASC;
```

Correlate transactions with users, databases and queries.
```sql
SELECT t.trx_mysql_thread_id AS connection_id,
       p.USER, p.DB, t.trx_state,
       TIMESTAMPDIFF(SECOND, t.trx_started, NOW()) AS age_seconds,
       t.trx_rows_locked, t.trx_rows_modified,
       p.INFO AS current_query
FROM information_schema.INNODB_TRX t
LEFT JOIN information_schema.PROCESSLIST p
    ON t.trx_mysql_thread_id = p.ID
ORDER BY t.trx_rows_locked DESC;
```

Find idle connections with open transactions.
```sql
SELECT p.ID, p.USER, p.DB, p.TIME, t.trx_started,
       t.trx_rows_locked, t.trx_rows_modified
FROM information_schema.INNODB_TRX t
JOIN information_schema.PROCESSLIST p
  ON p.ID = t.trx_mysql_thread_id
WHERE p.COMMAND = 'Sleep'
ORDER BY t.trx_started;
```

> A sleeping connection can hold locks. Row-lock counts are approximate; zero modified rows does not guarantee that terminating a session is harmless.

## 6. Query Performance and Indexes

Inspect table structure and indexes.
```sql
SHOW CREATE TABLE db_name.table_name\G
SHOW INDEX FROM db_name.table_name;
```

Inspect a SELECT execution plan without executing the SELECT.
```sql
EXPLAIN SELECT * FROM db_name.table_name WHERE id = 123;
```

Inspect a DELETE execution plan without deleting rows.
```sql
EXPLAIN DELETE FROM db_name.table_name
WHERE hotel_id = 'example' AND date >= '2027-01-01'
AND date < '2027-02-01';
```

Find expensive normalized queries by total execution time.
```sql
SELECT SCHEMA_NAME, DIGEST_TEXT, COUNT_STAR,
       ROUND(SUM_TIMER_WAIT / 1000000000000, 2) AS total_seconds,
       SUM_ROWS_EXAMINED, SUM_ROWS_SENT
FROM performance_schema.events_statements_summary_by_digest
WHERE DIGEST_TEXT IS NOT NULL
ORDER BY SUM_TIMER_WAIT DESC LIMIT 20;
```

Check slow query log configuration.
```sql
SHOW VARIABLES WHERE Variable_name IN
('slow_query_log', 'slow_query_log_file', 'long_query_time', 'log_output');
```

> Inspect `type`, `key`, `rows` and `Extra` in EXPLAIN. `ALL` indicates a full table scan. Do not create indexes blindly. EXPLAIN ANALYZE actually executes supported statements; it is not a safe substitute for plain EXPLAIN on production workloads.

## 7. Storage Engines and Table Sizes

Count tables by database and engine.
```sql
SELECT TABLE_SCHEMA, ENGINE, COUNT(*) AS total
FROM information_schema.TABLES
WHERE TABLE_TYPE = 'BASE TABLE'
GROUP BY TABLE_SCHEMA, ENGINE;
```

Find non-InnoDB application tables.
```sql
SELECT TABLE_SCHEMA, TABLE_NAME, ENGINE
FROM information_schema.TABLES
WHERE TABLE_TYPE = 'BASE TABLE' AND ENGINE <> 'InnoDB'
AND TABLE_SCHEMA NOT IN ('mysql', 'sys', 'performance_schema', 'information_schema');
```

Find the largest tables by estimated data and index size.
```sql
SELECT TABLE_SCHEMA, TABLE_NAME, ENGINE,
       ROUND((DATA_LENGTH + INDEX_LENGTH)/1024/1024, 2) AS size_mb
FROM information_schema.TABLES
WHERE TABLE_TYPE = 'BASE TABLE'
ORDER BY size_mb DESC LIMIT 20;
```

## 8. Connections and Server Health

Inspect connection limits and current utilization.
```sql
SHOW GLOBAL VARIABLES LIKE 'max_connections';
SHOW GLOBAL STATUS WHERE Variable_name IN
('Threads_connected', 'Threads_running', 'Max_used_connections',
 'Aborted_connects', 'Connections');
```

Inspect InnoDB lock and buffer pool counters.
```sql
SHOW GLOBAL STATUS WHERE Variable_name IN
('Innodb_row_lock_current_waits', 'Innodb_row_lock_waits',
 'Innodb_row_lock_time', 'Innodb_deadlocks',
 'Innodb_buffer_pool_reads', 'Innodb_buffer_pool_read_requests');
```

Check Linux resource usage.
```bash
uptime
free -h
df -h
df -i
vmstat 1 5
iostat -xz 1 5  # Requires sysstat.
```

Inspect MySQL service status and recent logs (adjust unit name if needed).
```bash
sudo systemctl status mysql --no-pager
sudo journalctl -u mysql --since '1 hour ago' --no-pager
```

Check MySQL error log location.
```sql
SHOW VARIABLES LIKE 'log_error';
```

## 9. Backup Troubleshooting

Inspect user and root cron schedules.
```bash
crontab -l
sudo crontab -l
```

Check backup cron execution history.
```bash
sudo journalctl -u cron --since yesterday --no-pager | grep -E 'DBBackupToHoland|backupToBucket'
```

Inspect backup processes without printing command-line passwords.
```bash
sudo ps -eo pid,ppid,user,etime,stat,comm | grep -E 'mysqldump|curl'
```

Inspect the backup process tree and process group (replace PID).
```bash
sudo pstree -p 12345
sudo ps -o pid,ppid,pgid,sid,stat,etime,comm -p 12345
```

Inspect local backup files and follow upload logs (example paths).
```bash
sudo ls -lh /home/devops/DB/backup/
sudo tail -n 30 /home/devops/DB/bucket/upload.log
sudo tail -f /home/devops/DB/bucket/backup.log
```

Check a completed SQL dump footer (not a full integrity test).
```bash
tail -n 10 backup.sql
```

Check gzip archive integrity when the file is actually gzip-compressed.
```bash
gzip -t backup.sql.gz
```

Create a consistent logical dump of an InnoDB database.
```bash
mysqldump -u root -p --single-transaction --quick --skip-lock-tables \
  --databases db_name > backup.sql
```

> This is an example backup command, not a complete production backup script. Check its exit status, use a unique temporary file, and publish only on success. Include routines/events if required. Avoid concurrent DDL. MyISAM/CSV consistency requires separate planning. A `.tgz` suffix alone does not compress a file. Verify the remote object and perform a restore test in an isolated environment.

## 10. Replication and Binary Logs

Check binary logging configuration and available logs.
```sql
SHOW VARIABLES LIKE 'log_bin';
SHOW BINARY LOGS;
```

Inspect source coordinates (use the command supported by your version).
```sql
-- MySQL 5.7 / 8.0
SHOW MASTER STATUS;
-- MySQL 8.4+
SHOW BINARY LOG STATUS;
```

Inspect replica status (use the command supported by your version).
```sql
-- Legacy syntax
SHOW SLAVE STATUS\G
-- Modern syntax
SHOW REPLICA STATUS\G
```

Check binary log retention configuration.
```sql
SHOW VARIABLES WHERE Variable_name IN
('expire_logs_days', 'binlog_expire_logs_seconds');
```

> Empty replica status does not prove that no downstream replicas exist. Never purge binary logs before checking all replicas and point-in-time recovery requirements.

## 11. Production Interventions — Caution

These commands change runtime state. Do not execute them as part of routine diagnostics. Recheck the connection ID and transaction immediately before acting.

Cancel the current statement without closing its connection.
```sql
KILL QUERY 12345;
```

Terminate a connection and roll back its uncommitted InnoDB transaction.
```sql
KILL CONNECTION 12345;
```

> KILL QUERY may leave an open transaction and its locks. Rollback can take time. MySQL connection IDs are not Linux PIDs. For a stuck backup, inspect the entire script chain first: killing only mysqldump may trigger upload of a partial file or binary log deletion if error handling is broken. Restarting an application can interrupt requests and recreate the same lock contention. Restarting MySQL is not a first-line fix.

## 12. Troubleshooting Checklist

- [ ] Check server resources and MySQL availability.
- [ ] Inspect process list and long-running queries.
- [ ] Identify metadata lock waits and row lock waits separately.
- [ ] Correlate blockers with active transactions and service users.
- [ ] Inspect indexes and query execution plans.
- [ ] For backup incidents, check cron, process tree and logs.
- [ ] Choose the least disruptive intervention; confirm rollback and backup risks.
- [ ] Recheck waits and application health after intervention.
- [ ] Confirm backup upload, integrity and isolated restore test.
- [ ] Document the incident and implement preventive fixes.

## 13. Incident Reference: Stuck MySQL Backup

A backup waited over nine hours for a metadata lock on `table`. Concurrent DELETE statements were also involved in InnoDB row-lock waits. After recreating the Lamasoo service, metadata lock waits were no longer reported, row-lock waits reached zero, and the backup upload progressed to 84.5%. Final upload completion and restore integrity were not confirmed in the observed logs. The underlying DELETE performance issue remained unverified.

Prevent recurrence: use transaction-based InnoDB dumps, plan nontransactional backups separately, check dump exit codes, use timeouts and flock, protect credentials, separate binary log retention from backup execution, and test restores.
