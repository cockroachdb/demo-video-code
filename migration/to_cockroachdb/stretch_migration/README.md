### Introduction

Moving a database from one place to another (e.g. on-prem -> cloud / cloud -> on-prem / GCP -> AWS etc.) usually means a maintenance window. You'll stop writes, take a backup, restore it somewhere else, point the application at the new address, and hope you didn't miss anything. The bigger the database, the longer the window, and the longer the window, the more there is to go wrong.

A stretch migration avoids the maintenance window entirely. Instead of copying a database from A to B, you temporarily stretch one cluster across both. You add nodes to the new infrastructure, let CockroachDB replicate data to the new nodes, move the application traffic to target the new infrastructure, then decommission the old nodes. Throughout a stretch migration, there's:

* Only ever one cluster
* Only ever only copy of data (so nothing to reconcile)
* Always a database for your applications to talk to

In this demo we'll migration a fictional workload from a fictional on-prem environment to a fictional cloud environment.

And this is what the infrastructure will look like at each step (note the purple boxes are where the bulk of the traffic will go at any one point):

```mermaid
flowchart LR
  subgraph s1 ["1 - Before"]
    a1[on-prem]
  end
  subgraph s2 ["2 - Stretch"]
    b1[on-prem] --- b2[cloud]
  end
  subgraph s3 ["3 - Cut over"]
    c1[on-prem] --- c2[cloud]
  end
  subgraph s4 ["4 - After"]
    d1[cloud]
  end
  s1 --> s2 --> s3 --> s4

  style a1 stroke:#9059FF,stroke-width:4px
  style b1 stroke:#9059FF,stroke-width:4px
  style c2 stroke:#9059FF,stroke-width:4px
  style d1 stroke:#9059FF,stroke-width:4px
```

The same approach works for on-prem to cloud, cloud to cloud, and one data centre to another. The only requirement is that the two environments can reach each other on a network, and that the latency between them is low enough for the cluster to be happy throughout (replication is synchronous, so writes will replicate between the two during the migration).

This demo performs a stretch migration with a running workload. Every node tags itself with a `--locality` of `infra=on-prem` or `infra=cloud`, and the workload prints the locality of the node that served each request, allowing you to follow the migration as it happens.

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)
* [edg](https://edg.run)

### Setup

Start the "on-prem" cluster of 3 nodes with plus an haproxy in front of them.

``` sh
docker compose -f migration/to_cockroachdb/stretch_migration/compose.yml up -d

docker exec -it node1 cockroach init --insecure
```

haproxy already knows about all six nodes, but the three cloud ones are declared as `disabled`, so nothing's routed to them to start with. Later into the migration, this is what turns the migration cut-over into a single config update.

The workload connects to haproxy, so only needs to be aware of its address. Export it as an env var into each of your terminals.

``` sh
export URL="postgres://root@localhost:26257?sslmode=disable"
```

### Run a workload

In a new terminal, start a workload of transactions that write a row and read it back. Alongside it, a `stats` query repeatedly asks for the id of the node it's connected to.

``` sh
edg all \
  --config migration/to_cockroachdb/stretch_migration/workload.edg \
  --url ${URL} \
  --max-conn-lifetime 20s \
  --max-conn-lifetime-jitter 5s \
  --tui
```

Short connection lifetimes mean the pool keeps picking fresh nodes, so the chart reflects where traffic is going now rather than the connections we first connected to. Over time (and as we redirect off the old nodes with haproxy, you'll see the workload slowly connecting over to just the new nodes).

On the stats page of the edg UI (press tab to reach it) every sample is against `infra=on-prem` (because we've not yet started our migration).

```
STATS     VALUE
locality  infra  infra=on-prem=30
```

### Stretch the cluster

Start the three cloud nodes. They join the existing cluster.

``` sh
docker compose \
  -f migration/to_cockroachdb/stretch_migration/compose.yml \
  -f migration/to_cockroachdb/stretch_migration/compose.cloud.yml \
  up -d
```

Confirm all six nodes are live.

``` sh
cockroach node status --url ${URL}
```

CockroachDB starts rebalancing replicas onto the new nodes as soon as they join, because it spreads replicas as widely as the cluster's localities allow for maximum resilience. Watch the replica count per node even out in the DB Console.

```sh
open "http://127.0.0.1:8080/#/overview/list"
```

Before cutting over, wait for the number of underreplicated ranges to drop to zero (eyeball in the UI, or run the following):

```sql
SET allow_unsafe_internals = true;

SELECT
  SUM((metrics->>'ranges.underreplicated')::DECIMAL)::INT8 AS underreplicated
FROM crdb_internal.kv_store_status;
```

### Cut over

At this point, the cluster is running across our on-prem and cloud infrastructure (aka "stretched" across them). All requests, however, are still going to the on-prem nodes.

Now point the traffic at the cloud nodes. haproxy's admin socket is published on port 9999, so this is two commands.

The first enables the cloud nodes and allows haproxy to send requests to them.

``` sh
printf "enable server cockroach-sql/node4
enable server cockroach-sql/node5
enable server cockroach-sql/node6
" | nc -w 2 localhost 9999
```

Wait a minute and you'll start to see requests hitting the cloud nodes. The delay is dictated by `--max-conn-lifetime` + `--max-conn-lifetime-jitter`.

The second disables the en-prem nodes, preventing the workload from making new connections to the on-prem nodes.

``` sh
printf "disable server cockroach-sql/node1
disable server cockroach-sql/node2
disable server cockroach-sql/node3
" | nc -w 2 localhost 9999
```

At this point, all new connections target the cloud nodes, so you'll see the on-prem stats value come down.

Existing connections stay on the on-prem nodes until they expire. With `--max-conn-lifetime 20s` and `--max-conn-lifetime-jitter 5s`, that's at most 25 seconds, and the on-prem count drops to zero with no errors. An application that doesn't cap connection lifetime would hold those connections indefinitely; in that case haproxy's `on-marked-down shutdown-sessions` closes them for you, at the cost of a handful of application request retries.

### Decommission the old nodes

Traffic is on the cloud nodes, but the on-prem nodes still hold replicas. Decommissioning moves those replicas off, and only reports success once every range has enough copies elsewhere.

``` sh
cockroach node decommission 1 2 3 --url ${URL} --wait=all
```

Once that returns, the on-prem machines are holding nothing, and can be switched off.

``` sh
docker compose \
  -f migration/to_cockroachdb/stretch_migration/compose.yml \
  -f migration/to_cockroachdb/stretch_migration/compose.cloud.yml \
  stop node1 node2 node3
```

The workload hasn't stopped, and the migration is done.

### Teardown

``` sh
docker compose \
  -f migration/to_cockroachdb/stretch_migration/compose.yml \
  -f migration/to_cockroachdb/stretch_migration/compose.cloud.yml \
  down
```

### Resources

* [Cloud migration demo](https://www.cockroachlabs.com/docs/stable/demo-automatic-cloud-migration)
* [Decommission nodes](https://www.cockroachlabs.com/docs/stable/node-shutdown#decommissioning)
