# PostgreSQL Production Incidents — Experience & Lab Runbook

Companion to `mysql-production-incidents.md`. English commands and short comments for on-call practice.

**Scope:** These are realistic production failure patterns, not independently verified incident reports or personal experiences. INC-01 is the PostgreSQL analogue of the observed MySQL/Lamasoo incident, not an observed PostgreSQL outage. Examples target PostgreSQL 14–18; verify version, privileges and deployment topology. Run fault injection only on disposable lab instances with synthetic data. Never fill a production disk, disable production maintenance, or terminate sessions blindly.

## Incident index

| ID | Scenario | Priority |
|---|---|---|
| 01 | pg_dump blocked by DDL or queued exclusive lock | High |
| 02 | Concurrent DELETE/UPDATE row-lock queues | High |
| 03 | Deadlock under concurrent writes | High |
| 04 | Idle in transaction holds locks | High |
| 05 | ALTER TABLE blocks application traffic | High |
| 06 | Missing index or bad execution plan | High |
| 07 | Connection exhaustion / pool saturation | High |
| 08 | WAL fills disk due to replication slot | High |
| 09 | Streaming replication lag | High |
| 10 | Logical replication apply failure | High |
| 11 | PostgreSQL killed by OOM | High |
| 12 | Long transaction prevents vacuum cleanup | High |
| 13 | Storage latency | High |
| 14 | Backup succeeds but restore fails | High |
| 15 | Accidental DELETE or DROP / PITR | High |
| 16 | Authentication or privilege failure | Medium |
| 17 | Read-only endpoint after failover | High |
| 18 | PostgreSQL fails to start | High |
| 19 | Temporary files exhaust disk | High |
| 20 | Overlapping backup jobs | Medium |
| 21 | Autovacuum falls behind / table bloat | High |
| 22 | Transaction ID wraparound risk | Critical |
| 23 | WAL archiving failure | High |
| 24 | Checkpoint pressure / WAL bursts | Medium |
| 25 | Standby query canceled by recovery conflict | Medium |
| 26 | Stale statistics / plan regression | High |

## First response

```bash
# Inspect host resources and service logs
uptime
free -h
df -h
df -i
iostat -xz 1 5 # Requires sysstat
sudo systemctl status postgresql
sudo journalctl -u postgresql --since '-30 min' --no-pager
sudo journalctl -k --since '-30 min' --no-pager
# Connect using an authorized account
psql -X -h localhost -U postgres -d postgres
```

On Debian/Ubuntu, inspect the actual cluster unit (e.g. `postgresql@16-main`) and `pg_lsclusters`; container deployments require their own logs. Avoid exposing query text or credentials in incident tickets.

```sql
-- Identify server and session activity
SELECT version(), pg_is_in_recovery();
SELECT pid, usename, datname, application_name, state,
       now()-xact_start AS xact_age, now()-query_start AS query_age,
       wait_event_type, wait_event, left(query,200) AS query
FROM pg_stat_activity WHERE pid <> pg_backend_pid()
ORDER BY xact_start NULLS LAST;
-- Identify actual blocking relationships
SELECT a.pid AS waiting_pid, b.pid AS blocking_pid,
       a.wait_event, a.query AS waiting_query, b.query AS blocking_query
FROM pg_stat_activity a
CROSS JOIN LATERAL unnest(pg_blocking_pids(a.pid)) AS x(pid)
JOIN pg_stat_activity b ON b.pid=x.pid;
```

`pg_blocking_pids` includes queue blockers; a blocker may itself be waiting. A zero PID can represent a prepared transaction; inspect `pg_prepared_xacts`. Use an authorized monitoring role such as `pg_monitor`. Empty output is a point-in-time observation, not proof of no locks. Statistics can be cumulative or delayed.

## INC-01 — Backup blocked by DDL

**Symptoms:** Backup hangs; application writes may queue behind exclusive DDL.

**Possible causes:** pg_dump normally takes ACCESS SHARE locks, compatible with ordinary DML. ACCESS EXCLUSIVE locks or queued DDL can block it.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, state, wait_event, pg_blocking_pids(pid), query FROM pg_stat_activity WHERE wait_event_type = 'Lock';
```

**Immediate mitigation:** Coordinate cancellation of the waiting DDL or backup; ensure failed dumps are never uploaded.

**Prevention:** Use pg_dump --lock-wait-timeout=10s, unique temporary files and exit checks; schedule DDL separately.

**Lab exercise:** Session A: BEGIN; LOCK TABLE lab IN ACCESS EXCLUSIVE MODE; Session B: run pg_dump on the lab database; ROLLBACK A.

**Recovery check:** Dump exits successfully, archive is readable and a test restore succeeds.

## INC-02 — Concurrent DELETE/UPDATE queues

**Symptoms:** Writes slow down; Lock/transactionid waits accumulate.

**Possible causes:** Overlapping rows, inconsistent lock order, large batches or poor indexes.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, pg_blocking_pids(pid), query FROM pg_stat_activity WHERE wait_event_type='Lock';
```

**Immediate mitigation:** Pause the offending worker or reduce concurrency; coordinate rollback if necessary.

**Prevention:** Use short transactions, bounded batches, appropriate indexes and consistent row ordering.

**Lab exercise:** A: BEGIN; UPDATE lab SET v=v+1 WHERE id=1; B: DELETE FROM lab WHERE id=1; inspect waits; ROLLBACK A.

**Recovery check:** Queue drains and application latency returns to baseline.

## INC-03 — Deadlock

**Symptoms:** SQLSTATE 40P01; one transaction aborted.

**Possible causes:** Transactions acquire resources in opposite order.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT datname, deadlocks FROM pg_stat_database;
```

**Immediate mitigation:** Retry the entire aborted transaction with bounded backoff.

**Prevention:** Consistent lock order; short transactions; monitor deadlock logs.

**Lab exercise:** A updates id=1; B updates id=2; A requests id=2; B requests id=1, all inside transactions. Roll back both afterward.

**Recovery check:** Retries succeed and deadlock rate returns to baseline.

## INC-04 — Idle in transaction

**Symptoms:** Idle session blocks DDL or holds an old snapshot.

**Possible causes:** Application forgot COMMIT/ROLLBACK or waits on external work.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, usename, now()-xact_start AS age, query FROM pg_stat_activity WHERE state LIKE 'idle in transaction%';
```

**Immediate mitigation:** Ask owner to commit or roll back; terminate only after impact review.

**Prevention:** Set appropriate idle_in_transaction_session_timeout and fix transaction lifecycle.

**Lab exercise:** A: BEGIN; SELECT * FROM lab; leave idle; B: ALTER TABLE lab ADD COLUMN note text; inspect and roll back A.

**Recovery check:** Idle transaction and blocked DDL disappear.

## INC-05 — Blocking ALTER TABLE

**Symptoms:** Requests pile up after a migration starts.

**Possible causes:** ACCESS EXCLUSIVE lock waits behind a long transaction and queues later requests.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, pg_blocking_pids(pid), query FROM pg_stat_activity WHERE wait_event_type='Lock';
```

**Immediate mitigation:** Cancel the waiting migration if safe; coordinate with deployment owner.

**Prevention:** Use lock_timeout, staged migrations and CREATE INDEX CONCURRENTLY where appropriate.

**Lab exercise:** A holds a transaction reading lab; B requests ALTER TABLE; C selects lab; observe queue, cancel B and roll back A.

**Recovery check:** Application requests resume; migration state verified.

## INC-06 — Missing index / bad plan

**Symptoms:** High CPU or latency; sequential scans on large tables.

**Possible causes:** Missing index, low selectivity or planner misestimation.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
EXPLAIN SELECT * FROM lab WHERE v=42;
```

**Immediate mitigation:** Throttle costly workload; review plan before adding indexes.

**Prevention:** Benchmark representative queries and index write overhead.

**Lab exercise:** Populate lab with synthetic rows; compare EXPLAIN before and after an index on v.

**Recovery check:** Measured latency and resource usage improve.

## INC-07 — Connection exhaustion

**Symptoms:** FATAL: remaining connection slots are reserved; pool timeouts.

**Possible causes:** Connection leak, too many workers, long transactions or oversized pools.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW max_connections;
SELECT state, count(*) FROM pg_stat_activity GROUP BY state;
```

**Immediate mitigation:** Reduce incoming concurrency and recover leaked connections; preserve admin access.

**Prevention:** Bound pool sizes across replicas of the application; monitor saturation.

**Lab exercise:** On a disposable instance with low connection limit, open bounded test sessions until rejected; close them.

**Recovery check:** New connections succeed and pool wait times normalize.

## INC-08 — WAL retained by replication slot

**Symptoms:** pg_wal grows; disk usage rises.

**Possible causes:** Inactive or slow slot retains WAL.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT slot_name, slot_type, active, restart_lsn, confirmed_flush_lsn FROM pg_replication_slots;
```

**Immediate mitigation:** Restore consumer or add capacity; drop slot only with explicit approval and resync plan. Never delete WAL files manually.

**Prevention:** Monitor retained WAL; evaluate max_slot_wal_keep_size and consumer recovery.

**Lab exercise:** Create a physical slot with immediate reservation on a disposable instance; generate bounded writes; inspect slot retention; drop lab slot.

**Recovery check:** Disk growth stops and consumer recovery is confirmed.

## INC-09 — Streaming replication lag

**Symptoms:** Stale reads or delayed failover readiness.

**Possible causes:** Network, replay bottleneck, storage or workload.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT application_name, state, sync_state, sent_lsn, write_lsn, flush_lsn, replay_lsn, pg_wal_lsn_diff(pg_current_wal_lsn(),replay_lsn) AS replay_gap_bytes FROM pg_stat_replication;
```

**Immediate mitigation:** Run on primary; reduce workload or restore replica connectivity. Avoid promoting a stale replica blindly.

**Prevention:** Monitor byte lag, replay progress and RPO.

**Lab exercise:** On lab standby pause replay with pg_wal_replay_pause(); generate bounded writes on primary; resume with pg_wal_replay_resume().

**Recovery check:** Replay catches up; validate read freshness.

## INC-10 — Logical replication apply failure

**Symptoms:** Subscription stops advancing; publisher slot grows.

**Possible causes:** Duplicate key, missing schema change, permission or worker failure.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM pg_stat_subscription;
```

**Immediate mitigation:** Inspect subscriber logs; reconcile conflicting data/schema with owner. Do not blindly skip transactions.

**Prevention:** Coordinate DDL, monitor apply errors and validate data consistency.

**Lab exercise:** Create lab publication/subscription; introduce a conflicting primary key on subscriber; inspect logs and resolve conflict.

**Recovery check:** Apply resumes and publisher/subscriber data agrees.

## INC-11 — OOM termination

**Symptoms:** Connections reset; recovery starts; kernel OOM logs.

**Possible causes:** High concurrent work_mem use, memory limits or excessive connections.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW work_mem;
SHOW shared_buffers;
SHOW max_connections;
```

**Immediate mitigation:** Check kernel/container OOM events; reduce workload and memory pressure before restarting.

**Prevention:** Budget memory for concurrent plan nodes and workers; set limits and alerts.

**Lab exercise:** Use a memory-limited disposable container and bounded concurrent sorts; stop at first failure.

**Recovery check:** No further OOM events; recovery completes.

## INC-12 — Long transaction prevents cleanup

**Symptoms:** Dead tuples grow; vacuum cannot remove old versions.

**Possible causes:** Old snapshot, idle transaction, slot xmin or prepared transaction.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, backend_xmin, xact_start, state FROM pg_stat_activity WHERE backend_xmin IS NOT NULL ORDER BY xact_start;
SELECT slot_name, xmin, catalog_xmin FROM pg_replication_slots;
```

**Immediate mitigation:** Coordinate ending the old transaction or recovering consumer.

**Prevention:** Bound transaction duration and monitor xmin age.

**Lab exercise:** Hold REPEATABLE READ snapshot in A; update rows in B; vacuum and observe; end A and vacuum again.

**Recovery check:** Old snapshot clears and cleanup progresses.

## INC-13 — Storage latency

**Symptoms:** Queries slow despite moderate CPU; IO waits rise.

**Possible causes:** Saturated storage, throttling, checkpoint or competing workload.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT wait_event_type, wait_event, count(*) FROM pg_stat_activity GROUP BY 1,2 ORDER BY 3 DESC;
```

**Immediate mitigation:** Check iostat and storage metrics; throttle competing jobs.

**Prevention:** Capacity plan IOPS and throughput; monitor latency.

**Lab exercise:** Use a dedicated throttled lab volume and bounded read/write workload.

**Recovery check:** Storage latency and query latency recover.

## INC-14 — Backup cannot be restored

**Symptoms:** Upload succeeded but restore reports errors or missing objects.

**Possible causes:** Corrupt archive, missing roles/extensions, incompatible tools or incomplete dump.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT version();
```

**Immediate mitigation:** Preserve backup; inspect pg_restore errors and test another known-good backup.

**Prevention:** Check dump exit status, checksum and isolated restore; back up globals separately.

**Lab exercise:** Create custom-format dump; restore to a fresh lab database with pg_restore --exit-on-error; validate data.

**Recovery check:** Restore succeeds and application-level checks pass.

## INC-15 — Accidental DELETE/DROP

**Symptoms:** Data missing after committed change.

**Possible causes:** Human error or faulty deployment.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT now(), pg_is_in_recovery();
```

**Immediate mitigation:** Stop harmful writes; preserve evidence and WAL; restore to separate instance before selective recovery.

**Prevention:** Test PITR, least privilege and migration approvals.

**Lab exercise:** Take lab physical base backup with WAL archiving; delete synthetic rows; recover separate instance to before deletion.

**Recovery check:** Recovered data verified; RPO/RTO measured.

## INC-16 — Authentication / privileges

**Symptoms:** Password authentication failed or permission denied.

**Possible causes:** Wrong secret, pg_hba rule, role grants or TLS mismatch.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT current_user, session_user;
SELECT * FROM pg_hba_file_rules WHERE error IS NOT NULL;
```

**Immediate mitigation:** Inspect server logs and exact client endpoint; correct narrow rule or grant.

**Prevention:** Test credential rotation and least privilege.

**Lab exercise:** Create lab login without table grant; reproduce denied SELECT; grant only SELECT.

**Recovery check:** Authorized connection works; unauthorized access remains denied.

## INC-17 — Read-only after failover

**Symptoms:** Writes fail with SQLSTATE 25006.

**Possible causes:** Client routed to standby or transaction configured read-only.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pg_is_in_recovery();
SHOW transaction_read_only;
SHOW default_transaction_read_only;
```

**Immediate mitigation:** Verify elected primary and routing; do not promote without fencing old primary.

**Prevention:** Test failover, endpoint discovery and split-brain prevention.

**Lab exercise:** Connect to lab standby and attempt a write; compare primary endpoint.

**Recovery check:** Writes succeed on intended primary; topology is consistent.

## INC-18 — Startup failure

**Symptoms:** Service fails to listen or repeatedly restarts.

**Possible causes:** Invalid configuration, permissions, disk full, port conflict or recovery issue.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SHOW config_file;
```

**Immediate mitigation:** If server is down use journalctl and cluster logs; fix confirmed cause. Never remove postmaster.pid blindly or use pg_resetwal as routine recovery.

**Prevention:** Validate configuration changes and maintain recovery procedures.

**Lab exercise:** Set invalid configuration on disposable instance; restart; inspect logs; revert.

**Recovery check:** Server accepts connections and recovery logs are clean.

## INC-19 — Temporary files fill disk

**Symptoms:** Sort/hash operations slow down; disk usage grows.

**Possible causes:** Large queries spill to disk or concurrent operations exceed capacity.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT datname, temp_files, temp_bytes FROM pg_stat_database ORDER BY temp_bytes DESC;
SHOW temp_file_limit;
```

**Immediate mitigation:** Cancel confirmed expensive query if safe; protect disk headroom.

**Prevention:** Tune queries and indexes; set appropriate temp_file_limit; avoid globally inflating work_mem.

**Lab exercise:** Set low session work_mem; sort bounded synthetic data; inspect temp statistics.

**Recovery check:** Temp growth and disk pressure stop.

## INC-20 — Overlapping backup jobs

**Symptoms:** Multiple dumps consume resources; storage uploads delayed.

**Possible causes:** Cron launches new run before previous completes.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT pid, application_name, query_start, state FROM pg_stat_activity WHERE application_name LIKE '%pg_dump%';
```

**Immediate mitigation:** Identify each job and safely stop duplicate chains without publishing partial artifacts.

**Prevention:** Use flock, bounded runtime, unique output names and exit checks.

**Lab exercise:** Run two lab backup wrappers with same flock lock; confirm second exits.

**Recovery check:** Only one backup runs; final archive verified.

## INC-21 — Autovacuum lag / table bloat

**Symptoms:** Table grows and queries slow despite stable live row count.

**Possible causes:** High churn, insufficient vacuum throughput or old snapshots.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT relname, n_live_tup, n_dead_tup, last_autovacuum, autovacuum_count FROM pg_stat_user_tables ORDER BY n_dead_tup DESC;
SELECT * FROM pg_stat_progress_vacuum;
```

**Immediate mitigation:** Remove cleanup blockers; consider targeted ordinary VACUUM during suitable load.

**Prevention:** Tune per-table autovacuum thresholds and monitor growth; VACUUM FULL requires exclusive lock and extra space.

**Lab exercise:** Disable autovacuum only on lab table; update/delete bounded rows; observe stats; re-enable and vacuum.

**Recovery check:** Dead tuple trend improves; note ordinary vacuum need not shrink file.

## INC-22 — Transaction ID wraparound risk

**Symptoms:** Warnings about transaction age; eventual refusal of commands requiring new XIDs.

**Possible causes:** Freeze vacuum cannot keep up or is blocked.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT datname, age(datfrozenxid) AS xid_age FROM pg_database ORDER BY 2 DESC;
SELECT relname, age(relfrozenxid) FROM pg_class WHERE relkind IN ('r','m') ORDER BY 2 DESC LIMIT 20;
```

**Immediate mitigation:** Escalate urgently; identify blockers and allow freeze vacuum with sufficient resources.

**Prevention:** Alert well before configured freeze limits; monitor database and relation age.

**Lab exercise:** Practice age monitoring and VACUUM FREEZE on lab table; do not attempt actual wraparound.

**Recovery check:** XID age decreases and warnings cease.

## INC-23 — WAL archiving failure

**Symptoms:** Archive failures increase; pg_wal grows; PITR coverage at risk.

**Possible causes:** Broken archive command, permissions, remote outage or full destination.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM pg_stat_archiver;
SHOW archive_mode;
```

**Immediate mitigation:** Restore archive destination or command; preserve WAL and add capacity if needed.

**Prevention:** Monitor archive freshness and failures; test continuous recovery chain.

**Lab exercise:** On disposable archive-enabled instance temporarily fail archive command; switch WAL; restore command and verify catch-up.

**Recovery check:** Archive succeeds and PITR chain is verified.

## INC-24 — Checkpoint pressure

**Symptoms:** Periodic latency spikes and high write activity.

**Possible causes:** Frequent requested checkpoints, bursty WAL or slow storage.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM pg_stat_bgwriter;
```

**Immediate mitigation:** Correlate checkpoint logs and storage latency; PostgreSQL 17+ also has pg_stat_checkpointer.

**Prevention:** Tune max_wal_size and checkpoint settings based on capacity and recovery objectives.

**Lab exercise:** Generate bounded lab write bursts and compare checkpoint metrics before/after.

**Recovery check:** Checkpoint frequency and latency improve without unsafe disk growth.

## INC-25 — Standby recovery conflict

**Symptoms:** Read query canceled due to conflict with recovery.

**Possible causes:** Primary cleanup or DDL conflicts with standby snapshot.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT * FROM pg_stat_database_conflicts;
```

**Immediate mitigation:** Retry query or route to suitable analytics endpoint.

**Prevention:** Balance max_standby_streaming_delay and hot_standby_feedback against lag and primary bloat.

**Lab exercise:** Hold long snapshot on lab standby; update and vacuum on primary; observe conflict or delay.

**Recovery check:** Read workload and replay lag meet targets.

## INC-26 — Stale statistics / plan regression

**Symptoms:** Previously fast query becomes slow after data changes.

**Possible causes:** Outdated statistics, skew or changed parameters.

**Diagnosis (read-only):**

```sql
-- Inspect relevant database state
SELECT relname, last_analyze, last_autoanalyze, n_mod_since_analyze FROM pg_stat_user_tables ORDER BY n_mod_since_analyze DESC;
EXPLAIN SELECT * FROM lab WHERE v=42;
```

**Immediate mitigation:** Compare plans; consider targeted ANALYZE after impact review.

**Prevention:** Tune analyze thresholds and statistics targets; track query performance.

**Lab exercise:** Load skewed synthetic data, compare plan before and after ANALYZE.

**Recovery check:** Plan estimates and observed latency improve.

## Lab setup and operational safeguards

```sql
-- Create synthetic data in a disposable database only
CREATE TABLE lab (id integer PRIMARY KEY, v integer NOT NULL);
INSERT INTO lab SELECT i, i % 100 FROM generate_series(1,10000) AS i;
```

Use separate psql sessions for concurrency exercises. End open transactions with ROLLBACK and reset the lab between scenarios. Replication, archiving and PITR exercises require separately configured disposable clusters; these exercises are outlines, not complete cluster setup guides.

```sql
-- Inspect a specific session before intervention
SELECT pid, backend_start, usename, datname, state, query FROM pg_stat_activity WHERE pid = 12345;
-- Cancel current statement only (example PID; verify identity first)
SELECT pg_cancel_backend(12345);
-- Terminate session only with approval; open transaction rolls back
SELECT pg_terminate_backend(12345);
```

Cancellation may leave a transaction open or aborted until the client rolls back. Verify locks and application health afterward. Do not terminate replication or maintenance workers indiscriminately.

```bash
# Create a custom-format logical backup; publish only on success
# Use authorized credentials via protected .pgpass or equivalent
umask 077
out="backup-$(date -u +%Y%m%dT%H%M%S)-$$.dump"
if pg_dump --lock-wait-timeout=10s -Fc -d appdb -f "$out.partial" && pg_restore -l "$out.partial" >/dev/null; then
  mv -- "$out.partial" "$out"
else
  echo 'Backup failed; do not upload' >&2
  exit 1
fi
# Test restore into a fresh isolated database (not production)
pg_restore --exit-on-error -d restore_lab "$out"
```

Archive listing is not proof of restore integrity. Validate roles, extensions, row counts and application invariants. Logical dumps are per database; physical backups plus continuous WAL archiving are needed for PITR. Avoid EXPLAIN ANALYZE on production writes: it executes the statement. Never manually delete pg_wal files.

## Incident record template

- Incident ID / date / environment:
- Alert and customer impact:
- PostgreSQL version and topology:
- Timeline and diagnostic evidence:
- Confirmed root cause vs hypotheses:
- Mitigation and approval:
- Recovery validation / RPO / RTO:
- Preventive actions and owners:
- Lab reproduction and lessons learned:

## Official reference links

- https://www.postgresql.org/docs/current/monitoring-stats.html
- https://www.postgresql.org/docs/current/explicit-locking.html
- https://www.postgresql.org/docs/current/routine-vacuuming.html
- https://www.postgresql.org/docs/current/continuous-archiving.html
- https://www.postgresql.org/docs/current/app-pgdump.html

Use documentation matching your installed major version.
