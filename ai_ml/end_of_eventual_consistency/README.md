### Introduction

This demo compares humans and agents claiming vouchers against a strongly consistent database (CockroachDB) and a single-writer database with read replicas (think RDS or any database with a single writer and one or more read replicas).

Each agent creates a voucher, checks whether it's claimed, claims it, then checks it again. Writes go to the writer, checks go to the reader (in CockroachDB's case the same URL is used for both reads and writes, these requests are load balanced across the cluster anyway).

### Prerequisites

* [edg](https://edg.run)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (local setup only)

### Setup

CockroachDB

```sh
docker compose -f _infra/compose.crdb.yml -f _infra/compose.haproxy.yml up -d
docker exec -it node1 cockroach init --insecure
```

Postgres (primary on 5432, hot standby on 5433)

```sh
docker compose -f _infra/compose.pg.yml up -d
```

Env vars

```sh
export CRDB_URL="postgres://root@localhost:26257/defaultdb?sslmode=disable"
export PG_WRITE_URL="postgres://root@localhost:5432/defaultdb?sslmode=disable"
export PG_READ_URL="postgres://root@localhost:5433/defaultdb?sslmode=disable"
```

### Humans and agents

edg runs two concurrent workloads over the same claim cycle differing only in think time (100ms for agents and 2s for humans, although this is pretty much arbitrary):

| Lane | Think time | Default count | Override |
|---|---|---|---|
| `agents` | 100ms | 10 | `AGENTS` |
| `humans` | 2s | 2 | `HUMANS` |

Both the human and the agent stage gets their own worker pool, so the human worker pool won't get starved by the agent worker pool.

### Demo

Run against CockroachDB, where reads and writes go to the same cluster (load-balanced to different nodes by haproxy).

```sh
WRITE_URL=${CRDB_URL} READ_URL=${CRDB_URL} \
edg all \
--config ai_ml/end_of_eventual_consistency/workload.edg \
--driver pgx \
--tui \
--pause
```

Run against Postgres, where writes go to a writer instance (as they would with any single writer instance database) and reads go to a read replica instance. This is of course for the purposes of the demo; you're unlikely to want to configure this split in reality (instead using read replicas for data that doesn't change frequently).

```sh
WRITE_URL=${PG_WRITE_URL} READ_URL=${PG_READ_URL} \
edg all \
--config ai_ml/end_of_eventual_consistency/workload.edg \
--driver pgx \
--tui \
--pause
```

### Teardown

```sh
make teardown
```
