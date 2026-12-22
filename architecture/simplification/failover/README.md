### Introduction

A primary database instance with a standby instance is a great step towards reducing downtime.

Failover, however, is a runbook. Something (or someone) has to notice the primary is gone, decide it's really gone, promote the standby, then repoint every application at a new address (unless your database driver supports multiple hosts).

With CockroachDB, failover is built into the architecture. There's no failing over from a primary because there is no primary. All of the nodes in a CockroachDB cluster are created equal.

This demo kills both architectures in the same way, during same workload, and shows you how long the database was down for.

In our "before" scenario, we're running against a Postgres primary instance with a secondary instance running alongside it.:

``` mermaid
sequenceDiagram
    participant app
    participant primary
    participant standby

    app->>primary: Write
    primary-->>app: OK
    primary->>standby: Async replication
    Note over primary: Primary dies
    app->>primary: Write
    app--xprimary: Unavailable
    app->>standby: Read
    standby-->>app: OK but stale
    Note over standby: Waits for a human to promote it
```

In our "after" scenario, our workload targets CockroachDB, where there's no primary node to lose. The worst you'll see when a node goes down is a request retry.

``` mermaid
sequenceDiagram
    participant app
    participant lb as Load balancer
    participant cluster as CockroachDB

    app->>cluster: Write
    cluster-->>app: OK
    Note over cluster: A node dies
    cluster-->>cluster: Surviving replicas elect new leaseholders
    app->>cluster: Write
    cluster-->>app: OK
```

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [k3d](https://k3d.io)
* [kubectl](https://kubernetes.io/docs/tasks/tools/#kubectl)
* [Helm](https://helm.sh/docs/intro/install/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html)
* [edg](https://edg.run)

### Create Kubernetes cluster

```sh
# Prepare mirror.
sh _infra/k3d_mirror.sh

# Populate mirror.
sh _infra/k3d_prefetch.sh

# Start cluster.
sh _infra/k3d_cluster.sh

# Install Chaos Mesh
sh _infra/k3d_chaos.sh
```

Export env vars into all terminals. To reduce the amount of downtime for Postgres, I've added both host URLs into the `PG_URL` env var. This allows the workload to switch to the standby when the primary is no longer available. If you don't have this configured (or it's not available for your database driver), you'll need to update your applications alongside your standby promotion.

``` sh
export PG_URL="postgres://root@localhost:5432,localhost:5433/defaultdb?sslmode=disable"
export CRDB_URL="postgres://root@localhost:26257/defaultdb?sslmode=disable"
```

### Before simplification

Start a Postgres primary and a streaming standby.

``` sh
kubectl apply -f _infra/kube/postgres.yaml
kubectl -n pg rollout status statefulset/postgres-primary
kubectl -n pg rollout status statefulset/postgres-standby
```

Create a table and seed it with 50,000 rows.

``` sh
edg all \
  --config architecture/simplification/failover/before.edg \
  --url ${PG_URL} \
  --nemesis \
  --tui
```

Check how far behind the standby is. The greater the lag, the more data you risk losing if it's never replicated from the primary to the standby; resulting in a non-zero RPO for this Postgres configuration.

``` sh
kubectl -n pg exec statefulset/postgres-primary -- psql -U root -d defaultdb \
  -c "SELECT state, sync_state, write_lag, flush_lag, replay_lag FROM pg_stat_replication;"
```

At 30s into the run, edg will kill the primary instance and you'll see downtime start to creep up. Reads will still work against the standby but there's no guarantee they'll be completely up-to-date with the primary.

Hopefully, you'll be made aware of the primary going down but recovery can only be as quick as A) you're notified, B) you've promoted the standby, and C) you've repointed any applications that were only aware of the primary.

``` sh
kubectl -n pg exec statefulset/postgres-standby -- \
  pg_ctl -D /var/lib/postgresql/data promote
```

The standby is now the primary and you're back in business (although not out of the woods). You'll still have to figure out a way of applying any data that failed to replicate from the primary. Running a rewind would discard it, so it has to come off the old primary beforehand and either:

* Demote the old primary to a standby and start replicating to it. There's no demote command, so you'll have to rewind or rebase its data directory onto the new primary's (`pg_rewind`, or a fresh `pg_basebackup`), then start it as a standby streaming from the new primary.

* Do all of the above, then switch back (stop writes, promote the old primary once it's caught up, and rewind the other node to follow it_. You end up where you started, having rewound both machines.

Until you do, you're not replicating anything, and the two data directories continue to drift apart.

``` sh
kubectl delete -f _infra/kube/postgres.yaml
```

### After simplification

Start a three-node CockroachDB cluster. The Kubernetes Service in front of it will send requests to all healthy nodes.

``` sh
kubectl apply -f _infra/kube/cockroachdb.yaml
kubectl -n crdb rollout status statefulset/cockroachdb
```

Create and seed the same table, with the same 50,000 rows and run the same workload, with the same `--nemesis` flag. `after.edg` kills a node at the same 30s mark.

``` sh
edg all \
  --config architecture/simplification/failover/after.edg \
  --url ${URL} \
  --nemesis \
  --tui
```

No promotion, no new address, no pager, and the run passes its `error_rate < 10` expectation. You'll likely see a few failed requests that were retried but you'll never see RPO (aka lost data).

### Teardown

``` sh
k3d cluster delete local
```
