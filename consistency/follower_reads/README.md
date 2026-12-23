### Introduction

A read in CockroachDB is normally served by a range's leaseholder at the current timestamp. That's what makes it strongly consistent. You're guaranteed to see the latest data.

It also means that if the request hit a different node, the request will be routed to the leaseholder to get that authoratative view of the data (and it'll have to wait on any pending write intents).

A **follower read** drops both costs by letting any replica serve the read. There are two kinds:

* **Strong follower reads**, which `GLOBAL` tables use. Still current, still strongly consistent (the cost is paid a write time)
* **Stale follower reads**, which read at a timestamp in the past, and are what this demo covers. These come in two forms:
  * **Exact staleness** - you provide a timestamp: `AS OF SYSTEM TIME '-10s'`.
  * **Bounded staleness** - CockroachDB provides a timestasmp: `AS OF SYSTEM TIME follower_read_timestamp()`, which resolves to roughly 4.8 seconds ago.

4.8 seconds is the interval after which every replica is guaranteed to have the data, so the read can be served locally and can't collide with an in-flight write.

``` mermaid
sequenceDiagram
    participant app
    participant follower
    participant leaseholder

    app->>leaseholder: SELECT
    Note over leaseholder: Waits on write intents
    leaseholder-->>app: Rows

    app->>follower: SELECT AS OF SYSTEM TIME
    Note over follower: Accept staleness, no intents in the way
    follower-->>app: Rows
```

This demo runs the same aggregate query against the same table twice, under the same write load. Firstly, a consistent read and secondly with a follower read. You'll see a comparison of the latency and contention between the two.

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

Create the table and seed 200,000 rows.

``` sh
edg up --config consistency/follower_reads/workload.edg --url ${URL}

edg seed --config consistency/follower_reads/workload.edg --url ${URL}
```

Connect to CockroachDB

```sh
cockroach sql --url ${URL} --set "prompt1=%/>"
```

The table has a secondary index on `state` storing `salary`, so the aggregate below is an index-only scan. There are only three states on purpose, this ensures readers fight writers over the same few index spans. A real salary table would have more states and much less contention.

``` sql
SELECT
  min("salary") AS min_salary,
  avg("salary") AS avg_salary,
  max("salary") AS max_salary 
FROM salary
WHERE "state" = 'CA';
```

### Run the workload

In a second terminal, watch the contention events the table accumulates.

``` sh
cockroach sql --url ${URL} --watch 5s -e \
  "SELECT num_contention_events
   FROM crdb_internal.cluster_contended_tables
   WHERE table_name = 'salary'"
```

Then run the workload. It's two stages of two minutes each, both with four writers inserting at 100 inserts per second and eight readers running the aggregate as fast as they can. The only thing that changes between them is whether the read is consistent read or a follower read.

``` sh
edg run \
  --config consistency/follower_reads/workload.edg \
  --url ${URL} \
  --tui
```

**Stage `strict`** reads at the current timestamp. Watch the contention counter climb, and the reader's p99.

**Stage `stale`** reads with `AS OF SYSTEM TIME follower_read_timestamp()`. The writers haven't changed and are still inserting at the same rate, but the reads no longer block on their intents, so contention stops growing and the reader's p99 drops.

Finally, there's an expectation to assert that the follower read's p99 latency was in fact lower than the consistent read's p99 latency.

``` edg
expect {
  follower_reads_lower_p99 stale.readers.read_stale.p99 < strict.readers.read_strict.p99
}
```

The CockroachDB Console shows the same information under Service Latency: SQL Statements (99th percentile) and SQL Statement Contention.

``` sh
open "http://127.0.0.1:8080/#/metrics/overview/cluster?preset=past-10-minutes"
```

### When to use stale reads

``` mermaid
flowchart TD
  start[Read query] --> rw{Read in order to write it back?}
  rw -- Yes --> strict[Consistent read]
  rw -- No --> tolerate{Can tolerate data ~4.8s out of date?}
  tolerate -- No --> strict
  tolerate -- Yes --> heavy{Read workload heavy?}
  heavy -- No --> strict
  heavy -- Yes --> cost{Contention, or readers far from the leaseholder?}
  cost -- No --> strict
  cost -- Yes --> stale[Stale follower read]
```

Reporting, dashboards, search listings, and recommendation queries usually qualify (along with any data that reads frequently and seldom written to, like reference data etc.). Anything that reads a row in order to write it back needs to be strongly consistent and therefore not a candidate for follower reads.

Note that `follower_read_timestamp()` reads into the past and will fail if the table was created less than ~4.8 seconds ago. That's only ever a problem within the first ~4.8 seconds of an table's life.

### Teardown

``` sh
edg down --config consistency/follower_reads/workload.edg --url ${URL}

docker compose -f _infra/compose.crdb.yml -f _infra/compose.haproxy.yml down
```
