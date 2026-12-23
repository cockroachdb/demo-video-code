### Introduction

Adding a column to a large table is something a team might schedule for 02:00. In a database that takes a table lock to do it, a hundred million rows or more necessitates a maintenance window and possibly a change request.

CockroachDB's "online schema changes" don't lock tables during schema changes. The `ALTER TABLE ... ADD COLUMN` query creates a background backfill job that updates data in chunks, at a pace that leaves the workload alone (achieved with Admission Control). The session that issued the `ALTER` waits on that job, but nothing else does: readers and writers carry on against the old version of the schema until the new one is ready, then swap to it atomically.

``` mermaid
sequenceDiagram
  participant dba as ALTER session
  participant app as Workload
  participant sql as SQL layer
  participant job as Schema change job

  dba->>sql: ALTER TABLE ... ADD COLUMN
  sql->>job: Create backfill job
  par Backfill
      job->>job: Write default into existing rows, chunk by chunk
  and
      Note over app: Workload, unaffected
  end
  job-->>sql: New schema version live
  sql-->>dba: ALTER TABLE
```

This demo runs a steady insert and read workload against the table, measures its latency for a minute, then adds a `NOT NULL DEFAULT` column while the workload keeps running, and measures it again. You'll see the backfill progress climb and the workload's p99 stay where it was.

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)
* [edg](https://edg.run)

### Setup

Start a 3-node cluster with an haproxy in front of it.

``` sh
docker compose -f _infra/compose.crdb.yml -f _infra/compose.haproxy.yml up -d

docker exec -it node1 cockroach init --insecure
```

Export the cluster URL (address of haproxy) into all terminals.

``` sh
export URL="postgres://root@localhost:26257?sslmode=disable"
```

Create the table and seed it. The table is pre-split into 16 ranges before the insert, so the seed and the later backfill are spread across every node from the start rather than piling into one range until it splits on its own.

``` sh
edg up --config online_schema_changes/large_tables/workload.edg --url ${URL}

edg seed --config online_schema_changes/large_tables/workload.edg --url ${URL}
```

The video uses 100 million rows on a 3-node GCE cluster. The config defaults to 2 million, which is enough to see the backfill take real time on a laptop. To pass a different number of rows, pass a ROWS env var to edg:

``` sh
ROWS=20000000 edg seed --config online_schema_changes/large_tables/workload.edg --url ${URL}
```

### Run the workload

There are two stages to this workload:

**baseline** - runs four writers inserting at 400 inserts per second and four readers doing point lookups, for 1 minute. This shows query latency before the change takes place.

**during_change** - runs the same load for 2 minutes but as it starts, a background worker fires off the schema change. This shows how (or whether) query latency is impacted by the schema change.

``` sh
edg run \
  --config online_schema_changes/large_tables/workload.edg \
  --url ${URL} \
  --metrics-samples 200000 \
  --tui \
  --pause
```

Watch the `add_settlement_column` row. The session issuing the `ALTER` waits for the backfill job it created, so that row's latency is the duration of the schema change in its entirety.

At 100 million rows the schema change takes minutes rather than seconds, so raise the `during_change` stage's `duration` to suit, otherwise the workload ends before the schema change does.

The run finishes with an assertion that the change didn't adversely affect the workload.

``` edg
expect {
  # Expect no more than 1% of requests to error as an absolute maximum.
  low_errors       error_rate < 1

  # Expect writes during the change to be no more than 20% slower than
  # than writes before the change.
  writes_stay_fast during_change.writers.insert_balance.p99 / baseline.writers.insert_balance.p99 < 1.2

  # Expect reads during the change to be no more than 20% slower than
  # than reads before the change.
  reads_stay_fast  during_change.readers.read_balance.p99 / baseline.readers.read_balance.p99 < 1.2
}
```

### What to look for

The Console tells the same story from the CockroachDB's perspective. The backfill is real work, so it shows up as CPU and disk write IOPS. The schema change is scheduled around foreground traffic, however, thanks to Admission Control, which will kick in and pace the schema change if your cluster's already running hot.

``` sh
open "http://127.0.0.1:8080/#/metrics/hardware/cluster?preset=past-10-minutes"
```

Follow the schema change as it happens with the following:

``` sh
cockroach sql --url ${URL} --watch 5s -e \
  "SELECT job_type, status, fraction_completed, running_status
   FROM [SHOW JOBS]
   WHERE job_type IN ('NEW SCHEMA CHANGE', 'SCHEMA CHANGE')
   ORDER BY created DESC
   LIMIT 5"
```

### Teardown

New column (if you want to re-run the workload)

```sh
cockroach sql --url ${URL} -e "ALTER TABLE account_balances_over_time DROP COLUMN IF EXISTS settlement_dt_balance_amt"
```

Table and data

```sh
edg down --config online_schema_changes/large_tables/workload.edg --url ${URL}
```

Infrastructure

``` sh
docker compose -f _infra/compose.crdb.yml -f _infra/compose.haproxy.yml down
```
