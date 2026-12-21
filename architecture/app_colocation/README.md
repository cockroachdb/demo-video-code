### Introduction

* Application and database co-location is critical to a great user experience.
* With a traditional, single-writer database, every request goes to wherever the writer instance lives (making large hops in multi-region setups and potentially breaching regulatory compliance).
* Moving the data closer to the user only helps if the application moves with it. Geo-partition the database but leave the app where it was, and you'll make things worse.

This demo runs three scenarios against one multi-region cluster.

| Scenario | Hops | p90 | p99 |
|---|---|---|---|
| 1 | EU user → US app → US data | 87.0ms | 91.8ms |
| 1 (contrast, US app) | US app → US data | 1.71ms | 2.08ms |
| 2, `MARKET=us` | EU user → US app → US data | 87.0ms | 91.6ms |
| 2, `MARKET=uk` | EU user → US app → EU data → US app → EU user | 170.4ms | 174.1ms |
| 3 | EU user → EU app → EU data | 1.78ms | 2.10ms |

### Setup

Cluster

``` sh
docker compose -f _infra/compose.crdb-mr.yml up -d

docker exec -it us-n1 cockroach init --insecure

# If for some reason the proxies come up before the cluster is initialised, they might not recover on their own. Give them a kick.
docker restart us-haproxy eu-haproxy
```

Capture URLs (run in all terminals)

```sh
# An app running in us-east-1, next to the US database nodes.
export US_URL="postgres://root@localhost:26257?sslmode=disable"

# An app running in eu-west-1, next to the EU database nodes.
export EU_URL="postgres://root@localhost:26258?sslmode=disable"

# An EU user reaching the US app.
export EU_USER_URL="postgres://root@localhost:26259?sslmode=disable"
```

### Scenario 1: regional app and database

Everything lives in `us-east-1`. The EU user experiences one crossing to reach the app (which fetches the data locally to the US).

```mermaid
sequenceDiagram
    EU user->>US app: 40ms
    US app->>US DB: 1ms
    US DB->>US app: 1ms
    US app->>EU user: 40ms
```

Database

``` sh
edg up --config architecture/app_colocation/data/scenario_1.edg --url ${US_URL}

edg seed --config architecture/app_colocation/data/scenario_1.edg --url ${US_URL}
```

Connect

```sh
cockroach sql --url ${US_URL}
```

Confirm the data really is in one region

``` sql
SELECT lease_holder_locality, COUNT(*)
FROM [SHOW RANGES FROM TABLE product WITH DETAILS]
GROUP BY 1;
```

Simulate an EU user searching for UK products

``` sh
MARKET=uk edg run \
  --config architecture/app_colocation/data/scenario_1.edg \
  --url ${EU_USER_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

Simulate an EU user searching for US products

``` sh
MARKET=us edg run \
  --config architecture/app_colocation/data/scenario_1.edg \
  --url ${EU_USER_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

Both come back at the same speed - ~87ms p90, and ~92ms p99. The table isn't partitioned, so it makes no difference whose products the user asks for; their request crosses the Atlantic either way.

For contrast, the same query from an application sitting next to the data:

``` sh
MARKET=uk edg run \
  --config architecture/app_colocation/data/scenario_1.edg \
  --url ${US_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

```mermaid
sequenceDiagram
    US user->>US app: 1.7ms
    US app->>US DB: 1ms
    US DB->>US app: 1ms
    US app->>US user: 1.7ms
```

Teardown

``` sh
edg down --config architecture/app_colocation/data/scenario_1.edg --url ${US_URL}
```

### Scenario 2: geo-partitioned database, application still in the US

The obvious fix is to move the data to the user (especially if regulations require you to). In the next scenario, EU markets keep their rows in `eu-west-1`, while everything else stays in `us-east-1`.

```mermaid
sequenceDiagram
    EU user->>US app: 40ms
    US app->>EU DB: 40ms
    EU DB->>US app: 40ms
    US app->>EU user: 40ms
```

Database

``` sh
edg up --config architecture/app_colocation/data/scenario_2.edg --url ${US_URL}

edg seed --config architecture/app_colocation/data/scenario_2.edg --url ${US_URL}
```

View data

``` sql
-- View number of products by region.
SELECT
  crdb_region,
  COUNT(*)
FROM product
GROUP BY 1;

-- View range locality (where data for each region is stored).
SELECT
  lease_holder_locality,
  COUNT(*)
FROM [SHOW RANGES FROM TABLE product WITH DETAILS]
GROUP BY 1;
```

Wait for both regions to appear in that second result before contining. Leases take up to a minute to move into their home region after seeding, and until they do, the UK rows are still being served from the US.

Simulate an EU user searching for US products

``` sh
MARKET=us edg run \
  --config architecture/app_colocation/data/scenario_2.edg \
  --url ${EU_USER_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

Simulate an EU user searching for UK products (worse)

``` sh
MARKET=uk edg run \
  --config architecture/app_colocation/data/scenario_2.edg \
  --url ${EU_USER_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

### Scenario 3: application colocated with the data

Deploy the application alongside the EU database nodes

```mermaid
sequenceDiagram
    EU user->>EU app: 1.7ms
    EU app->>EU DB: 1ms
    EU DB->>EU app: 1ms
    EU app->>EU user: 1.7ms
```

``` sh
MARKET=uk edg run \
  --config architecture/app_colocation/data/scenario_2.edg \
  --url ${EU_URL} -d 20s -w 8 --warmup-duration 5s \
  --tui \
  --pause
```

### Teardown

Everything

``` sh
make teardown
```