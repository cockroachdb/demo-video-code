### Introduction

Reaching for a cache is one of the most common ways an architecture grows a second system. Either because:

* Your database can't keep up with reads
* You've cargo-culted your way to a cache to "protect your database" (I've been here)

...so a cache goes in front of it, and the app needs to write to both your database and your cache.

The app updates the database, then invalidates the cache, and if that second write is delayed or fails, the cache keeps serving a value that's no longer in the database - with nothing to reconcile them.

Enter the "dual-write problem". Any ACID guarantees your database could previous offer, are out the window.

In this demo we run a cache-aside workload against Postgres and Redis, and count the reads that were served from the cache that no longer exist in the database. We then run the same workload against CockroachDB with the cache removed entirely. CockroachDB absorbs the read throughput the cache was there to provide and there's no second system to manage, no second write, and nothing to go stale.

Before simplification, a read is a round trip to two systems:

``` mermaid
sequenceDiagram
    participant app
    participant cache
    participant database

    app->>cache: Get value
    cache-->>app: Does not exist
    app->>database: Get value
    database-->>app: Value
    app->>cache: Set value
```

...and a write is two writes with no transaction around them:

``` mermaid
sequenceDiagram
    participant app
    participant cache
    participant database

    app->>database: Set value
    app->>cache: Delete value
```

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html)
* [edg](https://edg.run)

### Before simplification

Start Postgres and Redis.

``` sh
docker compose \
  -f _infra/compose.pg.yml \
  -f _infra/compose.redis.yml \
  up -d --wait
```

Create the table and seed six products. Both stores are named in the config, so `--url` isn't needed.

``` sh
edg all \
  --config architecture/simplification/cache_coherence/before.edg \
  --tui \
  --pause
```

Every cache hit is checked against Postgres and mismatches are counted as they're encountered. The `expect` block asserts that count is zero (which it won't be in this case).

The invalidation always succeeds, and it still isn't enough. A reader misses the cache and reads from Postgres. The writer then updates Postgres and `DEL`s the key in the cache. The reader, still holding the value it read, populates the cache - after the `DEL`. Redis now serves a value no longer exists in Postgres (and does so until the next write to that key).

Tear down Postgres and Redis before moving on.

``` sh
docker compose \
  -f _infra/compose.pg.yml \
  -f _infra/compose.redis.yml \
  down -v
```

### After simplification

Start a 3-node CockroachDB cluster behind an haproxy.

``` sh
docker compose \
  -f _infra/compose.crdb.yml \
  -f _infra/compose.haproxy.yml \
  up -d

docker exec -it node1 cockroach init --insecure
```

Export the URL

``` sh
export URL="postgres://root@localhost:26257/defaultdb?sslmode=disable"
```

Create the same table and seed the same six products and run the same workload with no cache. Reads go straight to the cluster, and a write is a single write.

Unlike the previous run (which we capped at 100 QPS for each query and limited to a single worker), the CockroachDB workload ramps up to 800 QPS for each query (2,400 QPS in total) across 8 workers.

``` sh
edg all \
  --config architecture/simplification/cache_coherence/after.edg \
  --url ${URL} \
  --tui \
  --pause
```

Zero stale reads. Readers are guaranteed to have a consistent view of the data.

### Teardown

``` sh
make teardown
```
