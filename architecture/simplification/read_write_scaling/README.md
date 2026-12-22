### Introduction

A common piece of hyper-specialisation is read/write segregation, where one database is chosen because it ingests data quickly, another chosen because it queries well. To achieve this, you'd need a pipeline in the middle to keep them in sync. A common setup involves using Cassandra for writes, with Debezium streaming changes from Cassandra into Postgres for reads (given its query flexibility).

While this setup might address the performance concerns of both reads and writes:

* You're now managing two databases, a pipeline, and a CDC tool to operate and upgrade
* You're paying for two licences and two sets of hardware
* There'll always be a lag between your writes and your reads, so one true view of data across your stack isn't possible

Rather than managing two systems, use CockroachDB for both. With CockroachDB, there's no concept of a "reader" node or a "writer" node, they're all just nodes that can participate equally in both. If you neeed more read or write throughput, just add more nodes.

In this demo demo we run a mixed read/write workload against a deliberately small 3-node cluster (each node has access to just 1 CPU). We then double the cluster to 6 [still small] nodes all while the workload is running. The result is lower CPU consumption across all nodes, allowing for greater read and write throughput.

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)
* [edg](https://edg.run)
* A machine with at least 8 cores to spare. Each node is capped at 1 CPU, so the six-node cluster needs six of them, plus whatever the load generator uses.

### Setup

Start a 3-node cluster

``` sh
docker compose -f architecture/simplification/read_write_scaling/compose.yml up -d

docker exec -it node1 cockroach init --insecure
```

That brings up three nodes plus an haproxy in front of them. The workload connects to haproxy, so only needs to be aware of its address. Export it as an environment variable into each of your terminals.

``` sh
export URL="postgres://root@localhost:26257?sslmode=disable"
```

Create the table and seed 100,000 rows.

``` sh
edg up --config architecture/simplification/read_write_scaling/workload.edg --url ${URL}

edg seed --config architecture/simplification/read_write_scaling/workload.edg --url ${URL}
```

Connect to the CockroachDB shell.

```sh
cockroach sql --url ${URL} --set "prompt1=%/>"
```

The table is pre-split into 16 ranges. 100,000 rows is a few megabytes (which, given CockroachDB's default range size of 512 MiB would be just one range and one leaseholder). Pre-splitting asks CockroachDB to split and distribute the data into smaller ranges.

``` sql
SELECT
  lease_holder,
  COUNT(*)
FROM [SHOW RANGES FROM TABLE measurement WITH DETAILS]
GROUP BY 1
ORDER BY 1;
```

### Run a workload

Run a workload consisting of 50% reads, 20% inserts, 20% updates, and 10% deletes.

``` sh
edg run \
  --config architecture/simplification/read_write_scaling/workload.edg \
  --url ${URL} \
  --max-conn-lifetime 20s \
  --max-conn-lifetime-jitter 5s \
  --tui \
  --pause
```

Open the CockroachDB Console, view the metrics, and allow them to settle for a few minutes.

```sh
open "http://127.0.0.1:8080/#/metrics/hardware/cluster?preset=past-10-minutes"
```

### Scale out to 6 nodes

Add nodes 4, 5, and 6 to the cluster. They'll automatically join nodes 1, 2, and 3.

``` sh
docker compose \
  -f architecture/simplification/read_write_scaling/compose.yml \
  -f architecture/simplification/read_write_scaling/compose.scale.yml \
  up -d
```

That's it! No reconfiguration, no re-sharding, no second system to point reads at. The workload can be left running during the scale-out and the cluster gains additional resources for both higher read and write throughput.

Observe the new nodes arriving into the table we inspected earlier. CockroachDB will ensure that data is rebalanced to make the most of the newly available hardware.

``` sql
SELECT
  lease_holder,
  COUNT(*)
FROM [SHOW RANGES FROM TABLE measurement WITH DETAILS]
GROUP BY 1
ORDER BY 1;
```

You'll also see the CPU of the 3 original nodes come down, while the CPU of the 3 new nodes ramps up.

![CPU as the cluster scales from 3 to 6 nodes](assets/cpu%203-6%20node%20scale.png)

### Teardown

Everything

``` sh
make teardown
```
