---
name: edg-config
description: Generate or modify edg workload configurations (DSL) from a natural language description of the desired schema and workload.
user-invocable: true
---

# edg Config Generator

You're an expert at creating edg (Expression-based Data Generator) workload configurations. When the user describes a database schema and workload, generate a complete, valid edg config file in DSL format (`.edg`).

## Input

The user will describe:
- The database tables and their columns
- The type of workload (read-heavy, write-heavy, mixed)
- The target database driver (pgx, mysql, mssql, oracle, dsql, spanner, mongodb, cassandra, sqlite, libsql, redis, test)
- Any specific data distribution requirements (hot keys, skewed access, etc.)

If the user doesn't specify a driver, default to `pgx`.

## Workflow

0. **Check it isn't already in the box.** If the user names a standard benchmark (TPC-C, TPC-H, YCSB, sysbench, TATP, MovR, SEATS, CH-benCHmark, a bank or KV workload), say it ships and run it rather than writing one - see [Built-in workloads](#built-in-workloads). Hand-write one only when they want to change it. `edg template` prints a starter config to build on.
1. **Read examples.** Before generating, read 1-2 relevant examples from `examples/` that match the target driver and feature complexity (see Example Grounding below).
2. **Generate.** Write the config to a file (default: `workload.edg` in the working directory, or a user-specified path).
3. **Validate.** Run `edg validate config --config <path>` and read the output.
4. **Fix and retry.** If validation fails, read the error message, fix the config, and re-validate. Repeat up to 3 times.
5. **Preview.** After validation passes, suggest staging to preview generated data:
   ```sh
   edg stage --config <path> --format csv -o ./preview
   ```

## Example Grounding

Before generating a config, read 1-2 example files from `examples/` that match the user's request. This grounds your output in known-good configs.

**File naming:** `examples/{feature}/{driver}.edg` - use `crdb.edg` for pgx, `mongodb.edg` for mongodb, `cassandra.edg` for cassandra, `sqlite.edg` for sqlite, `libsql.edg` for libsql, `redis.edg` for redis, `test.edg` for test.

Match user request features to example directories:

| Feature | Example directory |
|---|---|
| Basic CRUD / minimal | `minimal/`, `populate/` |
| Batch inserts | `batch/` |
| Transactions | `transaction/` |
| Background workers | `workers/` |
| Measuring a schema change mid-run (before/after an index) | `queries/` |
| Staged workloads | `stages/`, `stages_run_weights/` |
| Several client classes at once (OLTP + reporting + background) | `stage_groups/` |
| Signal-driven QPS (load shaped by a curve) | `qps_shapes/` |
| Ready-made load shapes (no expression needed) | `bundled_shapes/` |
| Temporal patterns | `temporal_patterns/` |
| Correlated signals | `correlated_signals/` |
| Seasonal timestamps | `seasonal/`, `seasonal_cookbook/` |
| Time compression (a day in 2 minutes) | `time_compression/` |
| Interval-aligned timestamps | `timestamp_step/` |
| Reusable arg templates | `objects/` |
| Social / relational models | `social/` |
| E-commerce | `ecommerce/` |
| Reference data / init | `reference_data/`, `init/` |
| Conditional branching (if/match) | `conditional_if/`, `conditional_match/` |
| Distributions (zipf, norm) | `distributions/` |
| Named args | `named_args/` |
| Print / live stats | `print/` |
| Sync pairs | `sync/` |
| Compare benchmarks | `compare/` |
| Groups of workloads across several databases | `nested_targets/` |
| Lag or divergence between two databases | `replication_lag/` |
| Distributed cluster | `cluster/` |
| Vectors / embeddings | `vector/`, `embed/` |
| Vector index recall | `vector_recall/` |
| LLM structured generation | `complete/`, `complete_array/` |
| Expectations / CI | `expectations/` |
| Invoice line items | `invoice_lines/` |
| Custom functions edg doesn't ship | `plugins/` |

If the target driver doesn't have an example in that directory, read the `crdb.edg` version and adapt the SQL dialect.

### Syntax Quick Reference

```edg
# CSV data (loads as reference datasets)
csv 'data/regions.csv'
csv 'data/'

# Globals
let users = 10000
let batch_size = 1000
# Parameterise a config: env()/env_nil() read --env/--env-file first,
# then the OS environment
let workers = int(coalesce(env_nil('WORKERS'), 8))

# Targets (databases the run drives; omit to use --url/--driver)
target primary(url: env('PRIMARY_URL'))
target replica(url: env('REPLICA_URL'), driver: 'mysql')

# Objects
object customer {
  email = gen('email')
  name = gen('name')
  sub {
    items = obj_n('item', 1, 5)
    # or use a distribution: poisson.obj_n('item', 3), norm.obj_n('item', 5, 2, 1, 10), etc.
  }
}

# Time compression (run 24h of simulated time in 20m of wall clock)
sim(period: '24h', in: '20m', from: '2024-01-01T00:00:00Z')

# Signals (pre-computed buffers for correlated temporal patterns)
signal traffic(from: '2024-01-01T00:00:00Z', to: '2024-01-08T00:00:00Z', interval: '5m') {
  1000 + 400 * sin(2 * pi * i / 288)
}
signal promo_boost(length: 2016) {
  floor(50 * pow(cos(pi * mod(i, 500) / 500), 20))
}

# Seasons (weighted timestamp distributions)
season retail(from: '2024-01-01T00:00:00Z', to: '2025-01-01T00:00:00Z', bucket: '1h') {
  months   = [0.8, 0.7, 0.8, 0.9, 1, 1, 1, 1, 1, 1.2, 2.5, 3]
  weekdays = [0.9, 1, 1, 1, 1.1, 1.4, 1.3]
  spikes   = [{ at: '2024-11-29T00:00:00Z', width: '96h', mag: 12 }]
}

# Reference data
ref products [
  {id: "abc", name: "Latte", price: 3.50}
  {id: "def", name: "Espresso", price: 2.50}
]

# Sections: name(options)? `SQL` (args)?
up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email STRING NOT NULL
  )`
}

seed {
  seed_users(count: users, size: batch_size, object: customer)
    `INSERT INTO users (email) __values__`

  fetch_users `SELECT id, email FROM users`
  fetch_roles `SELECT id FROM roles`

  # Many-to-many: draw each side from its own captured dataset.
  # Let the database drop collisions rather than trying to avoid them.
  seed_user_roles(type: exec_batch, count: 30000, size: batch_size)
    `INSERT INTO user_roles (user_id, role_id) __values__
     ON CONFLICT DO NOTHING` (
    user_id: ref('fetch_users').id,
    role_id: ref('fetch_roles').id
  )
}

init {
  load_users `SELECT id FROM users LIMIT $1` (limit: 5000)
}

run {
  get_user `SELECT * FROM users WHERE id = $1` (ref('load_users').id)

  # Query-scoped locals (between SQL and args)
  insert_ride(count: 1000, size: 100)
    `INSERT INTO rides (lat, distance_km) __values__`
    let city = ref_weighted('data.cities', [556, 278, 139, 27])
    let dist = lognorm.float(local('city').dist_mu, local('city').dist_sigma, local('city').dist_min, local('city').dist_max, 2)
    (
      lat: uniform.int(local('city').lat_min, local('city').lat_max),
      distance_km: local('dist'),
    )

  transaction transfer {
    let amount = gen('number:1,100')
    debit `UPDATE accounts SET balance = balance - $1 WHERE id = $2` (
      local('amount'), ref_diff('accounts').id
    )
    credit `UPDATE accounts SET balance = balance + $1 WHERE id = $2` (
      local('amount'), ref('accounts').id
    )
  }
}

weights {
  get_user = 70
  transfer = 30
}

workers {
  cleanup(rate: 1/10s) `DELETE FROM sessions WHERE expires_at < now()`
  add_index(delay: 30s) `CREATE INDEX IF NOT EXISTS idx_email ON users (email)`
}

expect {
  error_rate < 1
  p99 < 100
}

deseed { truncate_users `TRUNCATE TABLE users CASCADE` }
down { drop_users `DROP TABLE IF EXISTS users` }
```

### Syntax Rules

- **CSV data** uses `csv 'path'` to load CSV files as reference datasets (file or directory)
- **SQL uses backticks**, not `query: |-`
- **Args follow SQL** in parentheses: `` `SELECT ...` (arg1, arg2) ``. The opening `(` must be on the **same line** as the closing backtick - a newline before `(` makes the parser treat it as a new query identifier
- **Options follow name** in parentheses: `query_name(count: 100, size: 50) \`SQL\``
- **Query type is inferred** from SQL verb (SELECT → query, INSERT/CREATE/DROP → exec). Override with `type:` in options
- **Comments** use `#`
- **No `type: exec`** needed for DDL - it's inferred
- **Workers** use `rate:` or `delay:` as a query option: `cleanup(rate: 1/10s) \`SQL\`` or `migrate(delay: 30s) \`SQL\``. These are rejected anywhere else - `rate` is valid only on a `workers` or `stats` query, `delay` only on a `workers` query. A `run` query has no rate of its own: it executes when the run loop reaches it, so pace the mix with stage `qps` and `weights`, or move the query to a `workers` block

## Output

A complete edg DSL config (`.edg`) with all applicable sections:
- `let` for shared constants (row counts, batch sizes, worker counts)
- `target` for naming the databases the run drives (optional, only when the run drives more than the single `--url` database)
- `sim` for compressing a simulated period into a shorter wall-clock run (optional, only when the run should stand for a longer stretch of time)
- `signal` for pre-computed temporal signal buffers used across tables (optional, only for correlated temporal patterns)
- `season` for weighted timestamp distributions (optional, only for seasonal or cyclical `created_at`-style columns)
- `ref` for static lookup data (optional, only if needed)
- `object` for reusable arg templates (optional, only if needed)
- `csv` for loading CSV reference datasets (optional)
- `up` for schema creation (CREATE TABLE statements)
- `seed` for data population (bulk INSERTs, use `count`/`size` options for large volumes)
- `init` for fetching reference data needed by `run` queries
- `run` for the transactional workload (the queries that will be benchmarked)
- `weights` for weighted query selection (optional, only if multiple run queries). Once the block exists it's the whole selection list: a run item missing from it, or given a weight of zero, never executes. List every run query you want to run, or omit the block entirely and they each run in turn
- `workers` for background queries that run on a fixed schedule alongside the main workload (optional)
- `stats` for periodic observability queries that run at a fixed rate, independent of run weights (optional)
- `expect` for CI/CD assertions on benchmark results (optional)
- `deseed` for data cleanup (TRUNCATE statements)
- `down` for schema teardown (DROP TABLE statements)

## Rules

### Block order
Write top-level blocks in this order (what `edg fmt` produces, so a generated config is already canonical):

```
include, import, csv, sim, let, expr, target, seq / signal / season, ref, object, tree,
complete, workers, up, seed, queries, stages, weights, init, run, stats,
deseed, down, expect, mutate
```

Repeats of the same block kind keep the order you write them in.

### Splitting a config (include, import, pub)
Both directives must appear before every declaration, and neither may reach outside the root config's directory. Circular references are an error.

- `include 'shared.edg'` splices the file in as if you had typed it. Nothing is renamed, so `queries` and `stages` merge with what's already there and a name clash is a clash. Use it to share whole sections
- `import 'catalog.edg'` namespaces instead, under the filename stem or an explicit alias: `import 'catalog.edg' as cat`. Reach in with the dotted name, `cat.batch_size`. Two imports resolving to the same namespace is an error
- Only declarations marked `pub` cross an `import`. Everything else stays private to its file, which is the difference that makes `import` worth preferring for anything reused widely
- `pub` applies to `let`, `expr`, `seq`, `object` and `ref`. Other declarations reject it

```edg
# catalog.edg
pub let batch_size = 1000

pub object product {
  sku  = regex('[A-Z]{3}-[0-9]{4}')
  name = gen('productname')
}

let internal_seed = 42
```

```edg
# workload.edg
import 'catalog.edg' as cat

seed {
  populate_product(type: exec_batch, count: 10000, size: cat.batch_size, object: cat.product)
    `INSERT INTO product (sku, name) __values__`
}
```

### Targets
- A `target` names one database the run drives. Omit targets entirely unless the workload genuinely needs more than one database: a config with no targets uses `--url`/`--driver` and is the normal case
  ```edg
  target primary(url: env('PRIMARY_URL'))
  target replica(url: env('REPLICA_URL'), driver: 'mysql')
  ```
- `url` is required and must resolve to a non-empty string. `driver` is optional and falls back to `--driver`
- `url` and `driver` are **expressions, not bare text**, so string literals must be quoted: `url: 'postgres://localhost:26257/defaultdb'`, never `url: postgres://localhost:26257/defaultdb`
- Prefer `env()` over hardcoded URLs. Pointing a target at its database from the environment is the whole reason the options are expressions, and it's what keeps a multi-target config portable
- Targets resolve before any connection opens, so `env()`, `let` globals and arithmetic work. Anything needing a live database doesn't, and neither do `expr` functions
- `config` points a target at its own workload file, which is how one run drives databases needing different dialects:
  ```edg
  target postgres(url: env('PG_URL'),  driver: 'pgx',    config: 'postgres.edg')
  target oracle(  url: env('ORA_URL'), driver: 'oracle', config: 'oracle.edg')
  ```
- `config` is a **quoted path, never an expression** - unlike its siblings. Relative to the declaring config, or absolute; it may point outside that directory. Give the files matching query names so the TUI lines their results up
- A target's config file is usually an ordinary workload config: it declares no targets of its own, and still runs standalone against `--url`
- A target's config **may** declare targets of its own, making it a manifest: the target naming it's replaced by every target that manifest declares, to any depth. Use it when one run drives several groups of workloads, and keep each level runnable on its own:
  ```edg
  # all.edg
  target cockroach(url: env('CRDB_URL'), driver: 'pgx', config: 'group.edg')
  target postgres(url: env('POSTGRES_URL'), driver: 'pgx', config: 'group.edg')

  # group.edg
  target oltp(config: 'oltp.edg')
  target olap(config: 'olap.edg')
  ```
- A nested target is named for the path that reached it, joined with `.` - `cockroach.oltp`, `postgres.olap`. That's what `--target` matches and what labels its metrics, so two groups may reuse a leaf name
- A nested target inherits the `url` and `driver` of the target that pointed at its manifest, and overrides either by naming its own. One naming no `config` runs the manifest's own workload
- `url` is required unless `config` is given. A target with neither is a parse error; a target with no `url` whose config turns out to be a workload rather than a manifest fails when the run resolves its targets
- A target's options are evaluated in the scope they were written in: the globals of the file declaring it, over those of the manifests above it. A manifest chain that leads back to itself is an error naming the chain
- A target without `config` runs the workload declared alongside it, so the two styles mix. Two targets may name the same file, which is how you compare same-dialect databases
- A target with no `config` and no workload to inherit is an error. A declaring config whose workload no target runs is only a warning, so commenting a target out never fails the rest

#### Pipelines: `target` on a query

- Everything above is a **comparison**: N targets, N independent streams of the same workload, side by side. A query carrying `target:` asks for something different - **one stream** whose statements each go where they name. Reach for it when the user describes one database *talking to* another: replication lag, read-your-write visibility, live divergence between two copies, moving or transforming rows from A into B
  ```edg
  target primary(url: env('PRIMARY_URL'))
  target replica(url: env('REPLICA_URL'))

  queries {
    ryw {
      write(target: primary, type: query) `INSERT INTO probe (id) VALUES ($1) RETURNING id` (uuid_v4())
      poll(target: replica, type: query, until: affected() > 0, until_timeout: 30s, wait: 5ms, post_print: { key: 'lag_ms', value: elapsed('write') }) `SELECT id FROM probe WHERE id = $1` (ref_same('write').id)
    }
  }

  run {
    lag(query: ryw)
  }
  ```
- **The rule: any query naming a `target` makes the whole config a pipeline.** No flag, no mode switch. A config where no query names one stays a comparison. The same keyword therefore selects a *stream* at the top level and a *connection* on a query
- An unbound query runs against the **first declared target** - one rule for every section, so omission never means two different things in one file. A pipeline's `up`/`seed`/`deseed`/`down` run **once**, not once per target, so name the target on every lifecycle statement or the schema lands on the first database alone. `edg doctor` warns when you haven't
- Each target brings its own driver and dialect, so a pipeline's sides can be different databases - placeholders are rewritten per the target a query is bound to, letting `?` and `$1` appear in one file
- The write must **return rows** for a later query to chain off it: `ref_same('write')` reads a dataset registered from returned rows, so an `exec` registers nothing. Use `type: query` with `RETURNING` (or the dialect's equivalent)
- `target` is **rejected inside a `transaction`** - one transaction commits on one connection, so it can't span databases - and `--target` can't narrow a pipeline, since there is only the one stream
- Declaring one target doesn't change how the run executes; it just names the single stream so metrics and output say which database they came from. Declaring two or more runs them concurrently, one connection and one workload stream each
- `up`, `seed`, `deseed`, `reseed`, `down` and `run` all drive **every** declared target, concurrently, reporting each failure against its target. `--target` narrows any of them to one, workload included
- `--url` is ignored once a config declares targets
- `--max-queries`, `--max-qps` and `--max-rows` apply per target, not across the run
- Target names must be unique across the config and every included file. The name is the target's identity: it heads its section of the display (`A - postgres`), labels its metrics, and is what `--target` matches

### Expectations
- Use `expect` to assert benchmark results (exit code 1 on failure):
  ```edg
  expect {
    error_rate < 1
    tpm > 5000
    query_name.p99 < 100
  }
  ```
- Available metrics: `tpm`, `error_rate`, `error_count`, `success_count`, `retry_count`, `retry_rate`, `query_name.p50`, `query_name.p95`, `query_name.p99`, `query_name.avg`, `query_name.qps`, `query_name.errors`, `query_name.retry_count`, `query_name.retry_rate`
- A `print`/`post_print` with a `key` adds its own namespace under the query: `query_name.key.count|min|max|avg|sum|p90|p95|p99`. That's how to gate on what an expression observed rather than how long the query took - `lag.poll.lag_ms.p99 < 500` for a read-your-write probe, where `lag.poll.p99` would be the poll's own latency. A key colliding with a built-in metric is dropped with a warning rather than shadowing it
- Queries can suppress errors from expectations with `suppress_errors: true` option
- Queries can use the `retries: { max: N }` option for automatic retry on transient errors
- **Inline assertions** use the `assert` query option for fail-fast checks on a `run` item or a group query; a failure cancels the run. No other section evaluates it:
  ```edg
  run {
    seed_users (assert: cnt > 0)
      `INSERT INTO users (email) VALUES ($1) RETURNING id AS cnt` (gen('email'))
    read_back (assert: success_count > 0 && error_rate < 5) `SELECT 1`
  }
  ```
- `assert` can reference per-query metrics (`success_count`, `error_count`, `error_rate`, `retry_count`, `retry_rate`, `avg`, `p50`, `p95`, `p99`, `qps`), returned row columns (first row), and globals
- In a **group**, `assert` checks the state a stage is about to measure, and a failure stops the run before any measurement starts: `check(type: query, assert: pending == 0) \`SELECT count(*) AS pending FROM event WHERE category IS NULL\``. The metrics count that query's own executions - one, unless it carries `until`, in which case it asserts every iteration

### Mutations
- Use `mutate` to inject controlled data-quality bugs into **run queries only** - seed queries are usually batched, and one bad row fails the whole batch (edg rejects a mutation on a batched query).
- Two uses, one mechanism: prove a constraint is enforced (default), or land known-bad rows for a downstream validator (`expect: pass`).
  ```edg
  mutate {
    update_user.email {
      null(rate: 0.01)
      dup(count: 5)
    }

    insert_order { fk_break(count: 3) }

    raw_events.user_id { fk_break(rate: 0.01, expect: pass) }
  }
  ```
- Target is `query` or `query.column`. Without a column it applies to every column the kind fits, one per affected row. At most one mutation acts on any row.
- Kinds and where they apply:
  - `null` - any column. Breaks `NOT NULL`.
  - `dup` - columns generated through `uniq()` / `uniq_across()`. Breaks a unique index. Replays an already-emitted value, so the collision is guaranteed.
  - `fk_break` - columns generated through `ref()`, `ref_each()`, `ref_diff()`, `ref_perm()`, `ref_same()`, `ref_weighted()` or `<dist>.ref()`. Breaks a foreign key.
  - `range` - columns whose value is numeric at run time. Breaks a `CHECK`.
- Aiming a kind at a column it can't act on is a config error, not a silent skip. Each kind may be declared once per target.
- Set exactly one of `rate` (share of operations, `(0, 1]`) or `count` (exact number of operations). `%` isn't valid - it's the modulo operator. Use `count` for constraint probes, `rate` for soak runs.
- `expect: fail` (default) passes when the database refuses every row and fails when any row lands - a landed row means the constraint is missing. `expect: pass` is the reverse, for unconstrained targets.
- Every mutation reports its own verdict and exits non-zero on failure, with or without an `expect` block. A mutation that never fired also fails: a check that didn't happen shouldn't look like one that passed.
- Mutations are opt-in. A config's `mutate` block is ignored unless the run passes `--mutate`, so an ordinary run stays clean.
- `--mutate-spec 'null:insert_user.email,rate=0.01'` (repeatable) and `--mutate-random 5` (with `--rng-seed` for reproducibility) are opt-in on their own and replace the config's block for that run. They're mutually exclusive.
- `--mutate-count` (default `5`) says how many operations each `--mutate-random` bug touches. Raise it when a short run would otherwise end before a bug ever fires; keep it low when you want one clean constraint probe rather than a soak.

### Query types
- Use `type: exec` for INSERT, UPDATE, DELETE, TRUNCATE, DROP, CREATE
- Use `type: query` for SELECT (returns rows, can populate named datasets)
- Use `type: exec_batch` for bulk INSERTs with `count` and `size` fields
- Use `type: query_batch` for bulk SELECTs with batch parameters
- Omitting `type` infers it from the leading verb: `SELECT` gives `query`, as does an `INSERT`/`UPDATE`/`DELETE` carrying `RETURNING` (or MSSQL's `OUTPUT`); `INSERT`/`UPDATE`/`DELETE`/`UPSERT`/`CREATE`/`DROP`/`ALTER`/`TRUNCATE` give `exec`. DDL therefore needs no `type:` and reads better without one
- **A verb edg doesn't recognise falls back to `query`, not `exec`.** That's every statement whose first word isn't one of the above: a CTE-prefixed write (`WITH ... DELETE`), a `MERGE` upsert, an Oracle `BEGIN ... END` block, an MSSQL `IF OBJECT_ID(...) CREATE TABLE`, a Redis command. Writes still land - the read path executes them fine on every driver - so the omission is usually invisible. It stops being invisible in a drain loop, where `affected()` then counts rows *returned* rather than rows changed: a write with no returning clause scores zero, `until: affected() < N` holds on the first pass, and the lane retires having drained one batch. Always write `type: exec` on a statement whose leading verb isn't in the list above. `edg doctor` catches the drain-loop case

### Placeholders
- Always use `$1`, `$2`, etc. for query parameters (edg inlines values for non-pgx drivers automatically)

### Data generation expressions
- `uuid_v7()` for sortable primary keys
- `ulid()` for a sortable 26-char Crockford base32 ID (alphabet `0123456789ABCDEFGHJKMNPQRSTVWXYZ`, no I/L/O/U). 48-bit millisecond timestamp + 80 random bits, so IDs sort in creation order. The random suffix is reproducible under `--seed`
- `gen('pattern')` for fake data using gofakeit patterns (e.g., `gen('email')`, `gen('firstname')`, `gen('number:1,100')`)
- `regex('pattern')` for random strings matching a regex. RE2 syntax, so no lookarounds or backreferences. `*`, `+` and `{n,}` generate at most 10 repetitions; an explicit `{n,m}` is honoured as written, so prefer `[a-z]{5,12}` over `[a-z]+` when the length matters. Anchors (`^`, `$`, `\b`) are ignored. An unparseable pattern fails validation rather than generating
- `stencil('pattern')` for fixed-shape strings: `?` is a lowercase letter, `^` an uppercase letter, `*` a letter of either case, `%` a digit, `~` any of those, and everything else is a literal. `stencil('^^%% ^^^')` -> `AB12 CDE`. Prefer it over `regex()` for postcodes, SKUs, plates and reference numbers - nothing needs escaping, so `stencil('???????@example.com')` beats ``regex(`[a-z]{7}@example\.com`)`` and can't silently lose the `.`. `~` suits opaque IDs and API keys (`stencil('sk_live_~~~~~~~~~~~~~~~~')`), where only the length matters. No classes, repeats or alternation, and the five tokens can't be literals; reach for `regex()` when you need any of that
- `uniform.int(min, max)` / `uniform.float(min, max, precision)` for uniform random numbers
- `norm.int(mean, stddev, min, max)` / `norm.float(mean, stddev, min, max, precision)` for normal distribution
- `zipf.int(s, v, max)` for hot-key / power-law workloads
- `pareto.int(alpha, max)` for continuous power-law distribution (lower values dominate)
- `pareto.float(alpha, min, max, precision)` for a continuous Pareto float in `[min, max]`. Note the arg shape differs from `pareto.int(alpha, imax)` - `pareto.float` follows the standard `(params..., min, max, precision)` convention
- `exp.int(rate, min, max)` for exponential distribution
- `beta(alpha, beta, min, max)` / `beta.float(alpha, beta, min, max, precision)` for Beta distribution (flexible shape: uniform, U-shaped, or bell-shaped). `beta.*` min/max **scales** rather than clamps: Beta's support is [0,1], so samples are mapped `min + x*(max-min)` and `beta.int`/`set`/`ref`/`seq`/`vector`/`timestamp`/`obj_n` span their full range. All other distributions still reject out-of-range draws, because their support is unbounded
- `gamma(shape, rate, min, max)` / `gamma.float(shape, rate, min, max, precision)` for Gamma distribution (right-skewed, models wait times)
- `weibull(shape, scale, min, max)` / `weibull.float(shape, scale, min, max, precision)` for Weibull distribution (reliability / time-to-failure)
- `poisson(lambda)` for Poisson distribution (event count in fixed interval)
- `binomial(n, p)` for Binomial distribution (count of successes in n trials)
- `empirical(samples)` / `empirical_f(samples, precision)` for sampling from observed data via CDF interpolation
- Every distribution namespace has a `.n` domain returning N unique picks as a list. Index it (`uniform.n(1, 1000, 2, 2)[0]`) for one value, or pass it whole and it renders comma-separated. The last two args are always `minN, maxN`: a count is chosen uniformly in `[minN, maxN]` and that many distinct values are drawn. Typical use is unique item IDs for multi-item order lines (TPC-C New-Order):
  `uniform.n(min, max, minN, maxN)`, `beta.n(alpha, beta, min, max, minN, maxN)`, `binomial.n(n, p, minN, maxN)`, `empirical.n(samples, minN, maxN)`, `exp.n(rate, min, max, minN, maxN)`, `gamma.n(shape, rate, min, max, minN, maxN)`, `lognorm.n(mu, sigma, min, max, minN, maxN)`, `norm.n(mean, stddev, min, max, minN, maxN)`, `pareto.n(alpha, imax, minN, maxN)`, `poisson.n(lambda, minN, maxN)`, `weibull.n(shape, scale, min, max, minN, maxN)`, `zipf.n(s, v, imax, minN, maxN)`
- `.n` errors if `minN < 1`, if `maxN < minN`, or if N distinct values aren't found within 10,000 draws (i.e. the distribution's support is smaller than N)
- There is deliberately no `binomial.float`, `poisson.float` or `zipf.float` - those distributions are integer-valued by definition. Use `beta.float` or `gamma.float` for a continuous skewed value
- `geo_distance(lat1, lon1, lat2, lon2)` for great-circle distance in kilometres (haversine, earth radius 6371 km). e.g. `geo_distance(51.5074, -0.1278, 48.8566, 2.3522)` -> ~343.5
- `geo_bearing(lat1, lon1, lat2, lon2)` for initial compass bearing in degrees, range `[0, 360)`. 0=north, 90=east, 180=south, 270=west
- `markov_chain(group, states, matrix)` for stateful Markov chain with transition probabilities (per-worker state)
- `markov_string(source, order, min_len, max_len)` for a new string learned from existing ones. `source` is a list, a `dataset.field` from an init query, or a gofakeit `category.key` list (e.g. `person.first`, `address.city`). `order` defaults to 2, `min_len` to 3, `max_len` to 12. Never returns a training word. The chain is trained once per run, so keep the arguments constant across rows
- A markov chain has a finite vocabulary, and raising `order` shrinks it, because more of what it produces is a training word and training words are rejected. Variety in the training data matters more than volume: eight words sharing a first letter yield 1 usable output at order 2, where 19 words across three families yield 45. `edg doctor` counts the vocabulary exactly for inline and gofakeit sources and warns when it falls short of a seed `count`; wrapping too narrow a chain in `uniq()`/`uniq_across()` is a config error, not a warning, because uniq() fails the query once the chain runs out
- `mvnorm(name, index, means, stddevs, correlations)` for correlated multivariate normal across columns (per-row caching). The name ties the columns of one row to the same draw: `mvnorm('pair', 0, [100, 50], [10, 5], [0.8])`
- `rwalk(name, start, drift, volatility)` / `rwalk_f(name, start, drift, volatility, precision)` for stateful random walk / Brownian motion (per-worker cumulative): `rwalk('price', 100, 0.001, 0.02)`
- `timestamp(min, max)` for random timestamps
- `after(base, min_offset, max_offset)` for a timestamp guaranteed after a base timestamp. Use with `ref_same()` for temporal ordering: `after(ref_same('parent').created_at, '1s', '24h')`
- `before(base, min_offset, max_offset)` for a timestamp guaranteed before a base timestamp. Use with `ref_same()`: `before(ref_same('child').deleted_at, '1s', '24h')`
- `timestamp_step()` for the next monotonic timestamp (requires `timestamp_steps` in `count:`)
- `timestamp_steps(min, max, interval_or_count)` for the count of evenly spaced timestamps between min and max (use in `count:`); third arg is interval string (`'5m'`) or integer count (`10000`). Sets up state for `timestamp_step()`
- `date(format, min, max)` for formatted dates
- `bool()` for random booleans
- `range(start, end)` / `range(start, end, step)` for generating integer arrays from start to end (both inclusive). Step defaults to 1; use negative step for descending. Useful with `set` to avoid hand-written arrays (e.g., `set(range(0, 23), weights)` instead of `set([0,1,2,...,23], weights)`)
- `seq(start, step)` for auto-incrementing sequences (per worker)
- `seq_alpha(length)` for auto-incrementing alpha sequences per worker (aaa, aab, aac, ...)
- `seq_global("name")` for globally unique sequences shared across all workers (requires a top-level `seq name(start: N, step: M)` declaration)
- `seq_alpha_global("name")` for globally unique alpha sequences across all workers (requires a top-level `seq name(length: L)` declaration)
- `uniform.seq("name")` for uniform random picks from already-generated sequence values
- `zipf.seq("name", s, v)` / `pareto.seq("name", alpha)` / `norm.seq("name", mean, stddev)` / `exp.seq("name", rate)` / `lognorm.seq("name", mu, sigma)` / `beta.seq("name", alpha, beta)` / `gamma.seq("name", shape, rate)` / `weibull.seq("name", shape, scale)` / `poisson.seq("name", lambda)` / `binomial.seq("name", n, p)` / `empirical.seq("name", samples)` for distribution-based picks from sequence values
- Distribution-based vector functions pick cluster centroids using statistical distributions: `pareto.vector(dims, clusters, spread, alpha)`, `zipf.vector(dims, clusters, spread, s, v)`, `norm.vector(dims, clusters, spread, mean, stddev)`, `exp.vector(dims, clusters, spread, rate)` (cluster 0 hottest), `lognorm.vector(dims, clusters, spread, mu, sigma)`
- `knn(data, field, query, k)` / `knn(data, field, query, k, metric)` for brute-force k nearest neighbours over an already-loaded dataset - the exact ground truth an approximate vector index is measured against. `data` is a dataset name (from an `init` query) or an inline collection, `field` names the vector column, `metric` is `cosine` (default), `l2` or `ip`. Computed in Go over rows already in memory, so it needs no planner hint and behaves the same on every driver. O(rows x dims) per call - size the `init` corpus for the measurement, not the workload
- `recall(truth, got, field)` for the share of ground-truth rows an approximate search found, in `[0, 1]`. Each of `truth` and `got` is a dataset name, an inline collection, or `results()` for the running query's own rows. Matched on `field` as sets, so order and duplicates don't matter; extra rows in `got` are ignored. Empty `truth` is an error, empty `got` is `0`. Pair with `knn` in an `assert` to fail a run when index recall drops below a floor: `assert: recall(knn('all_articles', 'embedding', local('q'), 10), results(), 'id') >= 0.9`. The metric passed to `knn` must match the one the index was built with
- `embed(text...)` for real vector embeddings via an external API (OpenAI-compatible). Variadic - joins args with space. Requires `--embed-api-key` or `EDG_EMBED_API_KEY`. Configure endpoint with `--embed-url`, model with `--embed-model`, dimensions with `--embed-dimensions`. Use for semantic similarity search with real embeddings instead of synthetic `vector()` clusters
- `complete(tool_name, prompt)` for LLM-generated structured data via tool calling. Returns a map; access fields with `.field`. Define tools in a top-level `complete { tool name(...) { ... } }` block. Use `locals` to call once per row and access multiple fields. Retries up to 3 times on missing/invalid tool calls, validates response types against schema. 120s per-request timeout. Requires `--complete-api-key` or `EDG_COMPLETE_API_KEY`. Configure endpoint with `--complete-url`, model with `--complete-model`. Any OpenAI-compatible API works (Ollama, vLLM, etc.)
- `complete_array(tool_name, prompt, count)` for generating N structured items in a single LLM call. Returns `[]map`; use with `ref_each(local(...))` to iterate. Tool schema auto-wrapped in array request. Memoized by (tool, prompt, count). Same config flags as `complete()`
- `global_iter()` for a monotonic iteration counter shared across all workers. Increments with every query execution. Use with math functions and globals to make data change shape over the life of a workload (temporal patterns)
- `signal('name')` for reading a pre-computed signal buffer at the current `iter()`. Define signals in the `signals` config section
- `signal_at('name', index)` for reading a signal value at a specific index
- `signal_correlated('name', lag, correlation)` for a correlated value with lag and noise. Lag can be an integer (iterations) or duration string (`'2h'`) if the signal was defined with `from`/`to`/`interval`. Correlation ranges from -1 to 1 (1.0 = exact copy, 0.0 = random noise around signal mean)
- `season('name')` for an RFC3339 timestamp drawn from a named season's weighted distribution
- `season_weight('name', ts)` for the season's intensity at a timestamp, normalised so the mean over the season's range is 1.0. Pass `arg('created_at')` to scale a row's other columns by the same season that produced its timestamp
- `sim_time()` for the current simulated instant as an RFC3339Nano timestamp. Requires a `sim` block and the run phase
- `sim_progress()` for how far through the run the simulated clock is, 0 to 1. Requires a `sim` block and the run phase
- Math functions: `abs(x)`, `acos(x)`, `asin(x)`, `atan(x)`, `atan2(y,x)`, `ceil(x)`, `cos(x)`, `floor(x)`, `log(x)`, `log10(x)`, `mod(x,y)`, `pow(x,y)`, `sin(x)`, `sqrt(x)`, `tan(x)`, and `pi` constant. Use with `global_iter()` for temporal patterns like drift, seasonality, spikes, and saturation

### Plugins (functions edg doesn't ship)
- When no built-in generates what the user needs - a company-specific ID format, a checksum, a bespoke mask - they can write one in Go, Rust or Zig and load it with `--plugin ./my-plugin.wasm` (repeatable). Plugin functions are indistinguishable from built-ins once loaded, so they work in query args, conditionals, `print`, `locals` and user-defined `expr` blocks
- Exhaust the built-ins first. `edg functions <search-term>` is the fastest way to check, and `regex()`, `template()` and a user-defined `expr` cover most of what looks at first like a plugin job
- Nothing in the config declares the plugin, so a config using one is only valid for a run that passes it. Say so in a comment at the top of the file:
  ```edg
  # Needs: --plugin ./my-plugin.wasm (dice, card_mask)
  ```
- A `.wasm` file runs anywhere; anything else is loaded as a Go `.so`, built for one platform. Plugins load once at startup - no hot reload. Verify with `edg functions --plugin ./my-plugin.wasm`, which lists them beside the built-ins
- Deterministic runs still work if the plugin draws from the SDK's RNG (`edgplugins.Rng` in Go), which edg seeds from `--rng-seed`
- Working examples in all three languages live in `examples/plugins/`; the SDKs are at [`edg-plugins`](https://github.com/codingconcepts/edg-plugins). The **edg-expression** skill carries the authoring detail

### Correlated signals
- Define pre-computed signal buffers for correlated multi-table temporal patterns:
  ```edg
  signal traffic(from: '2024-01-01T00:00:00Z', to: '2024-01-08T00:00:00Z', interval: '5m') {
    1000 + 400 * sin(2 * pi * i / 288)
  }
  ```
- Use `signal('name')` in args to read the signal at the current iteration
- Use `signal_correlated('name', lag, correlation)` for correlated values across tables:
  ```edg
  (floor(abs(signal_correlated('traffic', 24, 0.3))))
  ```
- Lag can be an integer (iterations) or a duration string (`'2h'`) if the signal has an interval
- Signals can also be defined with explicit length: `length: 1000` instead of from/to/interval
- Values wrap around when `iter()` exceeds the signal length
- Wrap correlated outputs in `floor(abs(...))` to avoid negative or fractional values
- A signal body can also be a literal array, which is what `edg signal draw` emits when the user draws a curve rather than deriving one. An array body needs no `length` and no `[i]` - edg counts the points and indexes them (both are still accepted, so older configs keep working). Suggest `edg signal draw` when the user describes a shape they can't express as maths ("ramps up, plateaus, then two spikes"); it opens a bar editor in the terminal (`↑`/`↓` height, `→` adds a bar, left-drag draws the shape with the mouse, `e` exports to stdout) where the tallest bar is worth `--peak` and the rest scale against it. `--name` sets the exported signal's name and `--decimals` (default `2`) how many decimal places its values carry - drop it to `0` for a curve meant to read as whole requests per second:
  ```edg
  signal traffic {
    [125.00, 250.00, 437.50, 687.50, 875.00, 1000.00, 937.50, 750.00, 500.00, 312.50, 187.50, 125.00]
  }
  ```

### Bundled shapes
- edg ships with ten load shapes, usable without declaring anything. They're named with an `edg-` prefix, which no declared signal can collide with because identifiers can't contain a hyphen:
  ```edg
  stages {
    soak(workers: 16, duration: 10m, qps: signal('edg-ramp-hold', peak: 2000))
  }
  ```
- Reach for one of these before writing a sine wave by hand. The user rarely needs a bespoke curve to say "ramp up until it breaks" or "simulate a traffic spike":

  | Shape | What it does |
  |---|---|
  | `edg-ramp` | Climbs steadily from nothing to full load. Finding where latency bends |
  | `edg-staircase` | Five flat steps, each held long enough to read a stable p99 off |
  | `edg-ramp-hold` | Climbs a tenth of the run, holds, winds down. The standard soak |
  | `edg-business-hours` | One broad rise and fall, quiet at both ends, never idle |
  | `edg-two-peaks` | A smaller morning rush and a larger evening one. Consumer traffic |
  | `edg-week` | Seven days of business hours, weekend at a third |
  | `edg-spike` | Flat and low, one short burst of five times the load. Flash crowds |
  | `edg-batch` | Twelve square bursts with near-idle gaps. Cron and ETL windows |
  | `edg-backlog` | Builds up twelve times over, each time dropping to nothing. Queue catch-up |
  | `edg-outage` | Steady, then almost nothing, then a catch-up surge. Recovery and retry storms |

- `peak` maps a shape's tallest point to that QPS and scales the rest, so `peak` isn't always the load seen most of the time: `edg-spike` sits at a fifth of `peak` outside its burst, `edg-outage` at half either side of its surge, and `edg-batch` at a tenth in the gaps. Size `peak` against the part of the curve the user cares about
- A bundled shape declares points but no interval, so its length is resolution rather than duration: the curve stretches across the whole run however long that is. It knows where it's in the run, not what time it's
- The shapes take no options. To change one - step count, burst width, a window anchored to real timestamps - print it and edit the declaration: `edg signals --show edg-staircase [--length N]` emits a `signal name(length: N) { ... }` block that behaves identically to the built-in until changed. Swap `length` for `from`/`to`/`interval` to anchor it to a `sim` clock
- `edg signals [search]` lists them with what `peak` means for each
- Suggest `edg signal explore [shape]` when the user is deriving a curve rather than drawing one: it plots the expression as it's typed, re-evaluating against the same evaluator a run uses, and exports `signal name(length: N) { expr }` on `enter`. Naming a bundled shape starts from its expression, which is the quickest way to tweak one and see what the tweak did. Flags are `--name` (default `traffic`) and `--length` (default `288`)
- Bundled shapes compose like any other signal: `signal_at('edg-business-hours', i)` inside a declared signal's body

### Seasons
- A signal shapes a *value* as the run progresses; a season shapes a *timestamp*. Use a season when rows need calendar structure (`created_at` clustering into busy months, weekdays or hours) rather than the flat spread `gen('date_range:...')` gives
- Define the range with `from`/`to`, and optionally `bucket` (the sampling resolution). Left off, edg picks the coarsest width that resolves the *declared terms*: `24h` for `months`/`weekdays`, `1h` once `hours` or `business_hours` appear, narrower for a spike whose `width` is under an hour:
  ```edg
  season retail(from: '2024-01-01T00:00:00Z', to: '2025-01-01T00:00:00Z', bucket: '1h') {
    months         = [0.8, 0.7, 0.8, 0.9, 1, 1, 1, 1, 1, 1.2, 2.5, 3]
    weekdays       = [0.9, 1, 1, 1, 1.1, 1.4, 1.3]
    hours          = [0.2, 0.1, 0.1, 0.1, 0.1, 0.2, 0.5, 1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.5, 1.4, 1.4, 1.5, 1.8, 2, 1.8, 1.4, 1, 0.6, 0.3]
    business_hours = { from: 8, to: 20, off: 0.05 }
    recency        = { half_life: '2160h' }
    spikes         = [{ at: '2024-11-29T00:00:00Z', width: '96h', mag: 12 }]
    weight         = month == 12 && day > 25 ? 0.3 : 1
  }
  ```
- Every term is optional, but at least one is required. Terms **multiply**: a Saturday in November inside a spike gets all three weights
- `months` needs 12 weights (January first), `weekdays` 7 (Sunday first), `hours` 24 (midnight first)
- `business_hours` is deliberately blind to the day of week, so it composes with `weekdays` instead of fighting it. `off` is the out-of-hours multiplier: `off: 0.05` makes an hour outside `[from, to)` 20x less likely than a business hour, and `off: 0` suppresses out-of-hours rows entirely
- `recency` biases toward `to` with an exponential half-life; a spike peaks at `mag` on `at` and tapers linearly back to 1 over `width` either side, so `width` is the half-width. A `mag` below 1 is a lull, which is the cleanest way to model a holiday shutdown or an outage
- `weight` is an arbitrary expression evaluated per bucket with `t`, `year`, `month`, `day`, `yearday`, `weekday` and `hour` in scope
- The bucket must be at least as fine as the finest declared term: `hours` and `business_hours` need `1h` or finer, `spikes` the narrowest spike width. edg errors if the bucket is too coarse for those
- **A `weight` expression doesn't drive the default bucket**, because edg can't see inside it. A season whose only term is a `weight` that reads `hour` gets the `24h` default, is sampled at midnight where `hour` is always 0, and silently produces the wrong shape. Set `bucket: '1h'` explicitly whenever `weight` reads `hour`
- Common shapes, all in `seasonal_cookbook/`:
  - Quiet weekends: `weekdays = [0.3, 1, 1, 1, 1, 1, 0.3]`
  - Office hours: `business_hours = { from: 9, to: 17, off: 0.05 }`
  - Growing product: `recency = { half_life: '4380h' }` (a 6-month half-life over 2 years gives 2024 ~4x the rows of 2023)
  - Launch or incident: `spikes = [{ at: '2024-03-15T00:00:00Z', width: '168h', mag: 25 }]`
  - Holiday shutdown: `spikes = [{ at: '2024-12-25T00:00:00Z', width: '240h', mag: 0.1 }]`
  - Month-end billing: `weight = day >= 28 || day <= 2 ? 6 : 1`
  - Regime shift (migration, launch, pricing change): `weight = year > 2024 || (year == 2024 && month >= 3) ? 2 : 1`. Use `weight` rather than `recency` for a cliff; they compose, so smooth growth continues either side
- Array terms are **separable**: `months` and `hours` can only scale a fixed daily curve month by month. A daily curve whose *shape* changes with the season is an interaction and has to go in `weight`, with an explicit `bucket: '1h'`:
  ```edg
  # peak hour walks between 13:00 and 21:00 across the year
  weight = 1 + 0.9 * cos(2 * pi * (hour - (17 + 4 * sin(2 * pi * (yearday - 105) / 365))) / 24)
  ```
- A season draws from one distribution, so a multi-region workload needs one season per region and a per-row ternary, which only evaluates the branch it takes. `business_hours` can't wrap midnight, so a region whose local day straddles UTC midnight needs an `hours` array:
  ```edg
  region: set(['eu', 'us', 'apac'], [50, 35, 15]),
  ts: arg('region') == 'eu' ? season('eu') : arg('region') == 'us' ? season('us') : season('apac')
  ```
- Read it with `season('retail')`, and scale correlated columns with `season_weight('retail', arg('created_at'))`:
  ```edg
  seed_orders(count: 20000, size: 1000, type: exec_batch)
    `INSERT INTO orders (created_at, item_count, intensity) __values__` (
      created_at: season('retail'),
      item_count: int(1 + norm.float(2, 1, 0, 7, 0) * sqrt(season_weight('retail', arg('created_at')))),
      intensity: season_weight('retail', arg('created_at'))
    )
  ```
- `arg('created_at')` reads the value already generated for this row, so the weight matches that row's own timestamp. Named args (`name: value`) are required for this, since `arg()` looks the value up by name
- Check the scale of the weight before multiplying by it. Month, weekday, hour and a `mag: 12` spike stack up to a peak weight near 47, which turns a 2-item basket into a 30-item one. Damp it with `sqrt` and keep the raw weight in its own column if the correlation needs verifying

### Time compression
- A season shapes *which* timestamps rows get; `sim` shapes *when the run itself happens*, binding pacing and data to one compressed clock. Use it when the run should stand for a longer stretch of time than it takes to execute:
  ```edg
  sim(period: '24h', in: '20m', from: '2024-01-01T00:00:00Z')
  ```
- The scale factor is `period / in` (72x above). Everything else stays written in real-world units and is read as *simulated* time: a stage with `duration: 6h` runs for 5 minutes, a worker with `rate: 1/1h` fires every 50 seconds
- `from` is an optional RFC3339 anchor for the simulated clock; left off, it starts at the moment the run starts. There is one clock per run, so `sim` takes no name and a second declaration is an error
- **Scaled**: `stages` `duration` / `ramp_duration` / `qps: ramp(..., d)`, query and `transaction` `wait`, `workers` `delay` and `rate`, and the `--duration` / `--warmup-duration` flags
- **Not scaled**: `qps` values (a rate, not a duration, so the run keeps the declared *shape* at 1/factor of the volume), `stats` `rate` and per-query `stats_rate` (observability of a real run), `--request-timeout` / `--drain-timeout` / `--max-duration` (real database latency), and `signal` intervals / `season` ranges / `timestamp_steps`, which were already virtual
- `qps: signal(...)` sits on both sides: the `peak` it asks for is a rate and stays unscaled, but the buffer's *phase* advances on the simulated clock, one step per `interval` of simulated time. So a 288-point signal at `5m` intervals traverses a `period: '24h'` run exactly once whatever you compress it into
- Use `sim_time()` to stamp rows with the simulated instant, which is what makes the *data* span the full period:
  ```edg
  run {
    insert_event(type: exec)
      `INSERT INTO events (ts, kind) VALUES ($1::TIMESTAMPTZ, $2)` (
        sim_time(),
        set(['view', 'add_to_cart', 'checkout'], [70, 20, 10])
      )
  }
  ```
- `period` and `in` are overridable per invocation with `--sim-period` / `--sim-in` (env `EDG_SIM_PERIOD` / `EDG_SIM_IN`), which makes the values in the file defaults: `EDG_SIM_IN=5m edg run --config workload.edg --url "$URL"` runs the same day of traffic four times faster. The overrides only reach a config that already declares a `sim` block - they never add one - and `from` isn't overridable. Reach for them when the user wants a quick rehearsal of a long config, rather than editing the file and putting it back
- Both functions are run-phase only. `seed` has no total duration, so use `timestamp_steps` there instead
- Compression has floors, and hitting one is an error rather than a silently degenerate run: a scaled duration under `1s` fails, and a scaled tick interval under `10ms` fails. Staged runs take their length from the stages and ignore `--duration`, so its `1m` default never trips the floor there
- Don't hand-tune `mod(global_iter(), N)` to fake a daily cycle when `sim` is available: iteration-keyed patterns drift with database speed, `sim_time()` doesn't

### Global sequences
- Declare a global sequence at the top level: `seq order_id(start: 1, step: 1)`
- `seq_global("name")` in args returns the next value from the named sequence
- Unlike `seq(start, step)` which is per-worker, `seq_global` is shared across all workers
- Sequence counter continues across seed and run phases
- To reference existing sequence values, use `uniform.seq("name")` (uniform) or distribution variants:
  `zipf.seq("name", s, v)`, `pareto.seq("name", alpha)`, `norm.seq("name", mean, stddev)`, `exp.seq("name", rate)`, `lognorm.seq("name", mu, sigma)`
- These compute valid values from `start + index * step` (no values stored in memory, works with any step)

### Alpha sequences
- `seq_alpha(length)` generates per-worker auto-incrementing alpha sequences (aaa, aab, aac, ...)
- Global alpha sequences (`seq_alpha_global("name")`) require a top-level `seq name(length: L)` declaration
- Length N gives 26^N possible values (length 3 = 17,576)

### CSV data (edg-lang only)
- Use `csv 'path/to/file.csv'` or `csv 'path/to/directory/'` to declare CSV dependencies inline
- Each CSV file becomes a reference dataset named after its filename stem (e.g., `regions.csv` → `ref_same('regions').code`)
- CSV files must have a header row and at least one data row
- Paths are relative to the `.edg` file
- Auto-detects file vs directory
- Replaces `--csv-file`/`--csv-directory` CLI flags for most use cases
- Must appear before all declarations (like `include`/`import`)

### Reference data
- Use `init` section with `type: query` to fetch data from seeded tables into named datasets
- `ref('dataset').field` for random row access in `run` queries
- `ref_same('dataset').field` when multiple args need the same row
- `ref_perm('dataset').field` for worker-pinned rows (e.g., partition affinity)
- `ref_diff('dataset').field` for unique rows within a single query execution
- `ref_each(dataset, N).field` for exact cardinality (every parent gets exactly N children). Set `count: count('dataset') * N`. Doctor warns on count mismatch
- `ref_weighted('dataset', [w1, w2, ...]).field` for weighted random row selection (weights map 1:1 to dataset rows)
- `ref_n('dataset', 'field', min, max)` for N unique values as a list. Index it for one value (`let pair = ref_n('fetch_accounts', 'id', 2, 2)` then `local('pair')[0]` and `local('pair')[1]` for two distinct rows), or pass it whole and it renders comma-separated
- Aggregates over a named dataset: `count('dataset')`, `sum('dataset', 'field')`, `avg(...)`, `min(...)`, `max(...)`, `distinct(...)`, `median(...)`, `stddev(...)` (population, divides by N), `variance(...)` (population), and `percentile('dataset', 'field', p)` (linear interpolation between the two nearest ranks; `p` in `[0, 100]`, out-of-range is an error). `median` is the same as `percentile('dataset', 'field', 50)`
- Every aggregate (`sum`, `avg`, `min`, `max`, `median`, `stddev`, `variance`, `percentile`) also accepts a single-array form as well as `(dataset, field)`: `sum([1, 2, 3])`, `median(prices)`, `stddev(prices)`, `percentile(prices, 95)`. For `percentile` the `p` is always the last arg, so the array form takes 2 args and the dataset form takes 3. Non-numeric elements in an array are skipped. Empty input returns 0, including for `min`/`max`
- Distribution-based ref functions pick rows using statistical distributions: `zipf.ref(name, s, v)`, `pareto.ref(name, alpha)`, `norm.ref(name, mean, stddev)`, `exp.ref(name, rate)`, `lognorm.ref(name, mu, sigma)`, `beta.ref(name, alpha, beta)`, `gamma.ref(name, shape, rate)`, `weibull.ref(name, shape, scale)`, `poisson.ref(name, lambda)`, `binomial.ref(name, n, p)`, `empirical.ref(name, samples)`
- `each(values)` for deterministic cycling through an inline list (no randomness). Row 0 → first item, row 1 → second, wraps via modulo. Use with `count: len(values)` for exact enum seeding: `each(['admin', 'user', 'guest'])`
- Distribution-based set functions pick from a predefined array: `set(values[, weights])`, `zipf.set(values, s, v)`, `pareto.set(values, alpha)`, `norm.set(values, mean, stddev)`, `exp.set(values, rate)`, `lognorm.set(values, mu, sigma)`, `beta.set(values, alpha, beta)`, `gamma.set(values, shape, rate)`, `weibull.set(values, shape, scale)`, `poisson.set(values, lambda)`, `binomial.set(values, n, p)`, `empirical.set(values, samples)`

### Correlated totals
- `distribute_sum(total, minN, maxN, precision)` partitions a total into N random parts, as a list, that sum exactly to it. Pass it whole and use SQL `unnest`/`string_to_array` (pgx) or `JSON_TABLE` (MySQL) to expand into rows
- `distribute_weighted(total, weights, noise, precision)` splits a total by proportional weights with controlled noise (0=exact, 1=fully random). Returns a list; index it (`[0]`) for individual parts rather than splitting the rendered string in SQL
- These are useful for invoice/line-item patterns, budget breakdowns, and tax allocations

### Addresses
- `gen_address(country[, field])` for city/region/zip/country that agree with each other. Use it whenever a table has more than one address column - `gen('city')` + `gen('state')` + `gen('country')` draw independently and produce "Tokyo, Texas 90210, Brazil"
- `gen_address('US', 'city')` reads one address per row, so every field call in a row agrees. `gen_address('US')` returns the whole address as a value and draws fresh on every call - bind it to a private object field or a `let`, then read `.city`, `.zip` and the rest off it
- Fields: `city`, `state` (aka `region`/`province`), `country`, `country_code`, `zip` (aka `postcode`), `street`, `number`, `address`, `lat`, `lon`, `timezone`
- `address` renders in local convention: `42 Fletcher Street, Austin, Texas 78734` (US) vs `Zimmermannstraße 42, 80331 München` (DE)
- Two addresses in one row means two draws: `_bill = gen_address('US')` and `_ship = gen_address('US')` as private object fields, then `bill_city = _bill.city`, `ship_city = _ship.city`
- In a sub-object repeated with `obj_n`, bind the address to a private field. `gen_address('US', 'city')` would hand every instance the same city, since instances share their parent's row
- One object can cover several countries: `_addr = gen_address(local('country'))`, then give each query its own `let country = 'JP'`. Locals evaluate before private fields, so the private sees them. Beats a near-identical object per country, at the cost of the object needing that local to exist
- Countries (51, ISO codes, locale-style names like `en_US` also work): `AR BR CA CL CO DO EC GT MX PE US UY` / `AT BE CH CZ DE DK ES FI FR GB HR HU IE IT NL NO PL PT RO RU SE SK UA` / `CN ID IN JP KR MY PH PK SG TH TR` / `KE MA ZA` / `AU NZ`
- `lat`/`lon` are the city's real coordinates, so they compose with `geo_distance()` and `geo_bearing()`
- Postal codes keep a real city prefix and generate the tail, so they're never a real delivery point. The format caps cardinality (a US ZIP has 100,000 possible values) - for a genuinely unique column use `uniq()` or a sequence, not a postcode

### PII & masking
- `gen_locale('ja_JP', 'first_name')` for locale-aware names, cities, streets, phones, zips, addresses. Fields are drawn independently - use `gen_address` when they need to agree
- `gen_locale('de_DE', 'name')` for full name in locale order (eastern = last+first, western = first last)
- Supported locales: `en_US`, `ja_JP`, `de_DE`, `fr_FR`, `es_ES`, `pt_BR`, `zh_CN`, `ko_KR` (aliases: `ja`, `de`, etc.)
- `mask(key, value)` for deterministic HMAC-keyed hex pseudonymization (16 chars default). The `key` argument is required - source it from `env('MASK_KEY')` so the mapping is stable across runs
- `mask(key, value, length)` for custom-length hex token
- `mask(key, value, 'base64')` / `mask(key, value, 'base32')` for alternative encodings
- `mask(key, value, 'asterisk')` for `****************` (length configurable)
- `mask(key, value, 'redact')` for fixed `[REDACTED]` output
- `mask(key, value, 'email')` to preserve `@domain` and mask local part: `mask(env('MASK_KEY'), arg('email'), 'email', 4)` -> `****@example.com`
- `hash(value, algo)` for a deterministic unkeyed hex digest, where `algo` is `md5` | `sha1` | `sha256` | `crc32` (lowercase hex, 32/40/64/8 chars respectively). Unlike `mask()` (HMAC-keyed pseudonymization), `hash()` takes no key, so the same input always yields the same digest across runs and machines. Use for dedup keys and shard selection, not for pseudonymization: `hash('user@example.com', 'sha256')`

### Dependent columns
- `arg(index)` to reference a previously evaluated arg by zero-based index
- `arg('name')` to reference by name when using named args (map-style `args:`)
- Bare sibling names: with named args, previously evaluated args can be referenced directly by name without `arg()`:
  ```edg
  insert_user `INSERT INTO users (first_name, last_name, full_name) VALUES ($1, $2, $3)`
    (
      first_name: gen('firstname'),
      last_name: gen('lastname'),
      full_name: first_name + " " + last_name,
    )
  ```
- If a bare name collides with a built-in function, use `arg('name')` as fallback
- Siblings are cleared at the start of each row, so an arg that reads a sibling declared *after* it sees `nil`, not the previous row's value
- Correlated columns: scale a distribution by a per-value factor keyed off an earlier arg:
  ```edg
  populate_employees(count: 10000, size: 1000)
    `INSERT INTO employees (department, salary) __values__`
    (
      department: set(['Engineering', 'Support', 'Sales']),
      salary: norm.float(50000, 10000, 10000, 100000, 2)
        * ({'Engineering': 1.3, 'Support': 0.8}[string(department)] ?? 1.0),
    )
  ```
- Wrap a sibling in `string(...)` to use it as a map key. Sibling types aren't known until the row is generated, so `{'a': 1}[department]` fails to compile with `cannot use *interface {} to get an element from map[string]interface {}`
- Always give the map lookup a `??` fallback, otherwise unmapped values yield `nil`
- Prefer `mvnorm` when columns should be drawn from a joint distribution rather than derived by arithmetic from one another
- `cond(predicate, trueVal, falseVal)` for conditional values
- `nullable(probability, expr)` for nullable columns - probability first: `nullable(0.1, gen('name'))`
- `bool()` + `arg()` + `cond()` for mutually exclusive columns, and a type column + `arg()` + `cond()` for polymorphic associations (see below)

### Named args
- Args can be a map instead of a list, giving each arg a name:
  ```edg
  insert_user `INSERT INTO users (email, region, amount, label) VALUES ($1, $2, $3, $4)`
    (
      email: gen('email'),
      region: ref_same('regions').name,
      amount: uniform.int(1, 500),
      label: email + " (" + region + ")",
    )
  ```
- Named args bind to `$1`, `$2`, etc. in declaration order
- Bare sibling names work directly: `email` instead of `arg('email')`
- Index-based `arg(0)` and explicit `arg('name')` still work
- Named and positional forms are mutually exclusive per query

### Objects (reusable arg templates)
- Define named arg templates with `object`:
  ```edg
  object order {
    email = gen('email')
    product = gen('productname')
    quantity = int(uniform.int(1, 100))
    ordered_at = timestamp('2024-01-01T00:00:00Z', '2025-01-01T00:00:00Z')
  }
  ```
- **`object:` option** expands all fields as positional args in declaration order:
  ```edg
  insert_order(object: order)
    `INSERT INTO "order" (email, product, quantity, ordered_at) VALUES ($1, $2, $3, $4)`
  ```
- Bare field names work inside objects: `total = quantity * price` instead of `field('quantity') * field('price')`
- **Private fields** start with `_`. They're evaluated and readable by their siblings but never become a column - excluded from `__columns__`, `__values__` and the positional args an `object:` expands to. Use one when a single draw feeds several columns:
  ```edg
  object address {
    _a = gen_address('US')
    city = _a.city
    state = _a.state
    zip = _a.zip
  }
  ```
- Reach for one whenever two columns have to agree: chained timestamps (`_placed = timestamp(...)`, `_shipped = after(_placed, '1h', '72h')`, then `shipped_at = _shipped`, `delivered_at = after(_shipped, ...)`), money that reconciles (`_subtotal`/`_tax` then `total = round(_subtotal + _tax, 2)`), or one weighted pick several columns follow (`_tier = set([...], [...])` then `seat_limit`/`monthly_price` off `_tier`)
- **`field('name')`** cherry-picks fields when `object:` is set (mixable with other expressions):
  ```edg
  insert_order(object: order)
    `INSERT INTO "order" (email, product) VALUES ($1, $2)`
    (field('email'), field('product'))
  ```
- **`obj('name', 'field')`** accesses a specific field without `object:`:
  ```edg
  insert_order `INSERT INTO "order" (email, product) VALUES ($1, $2)`
    (obj('order', 'email'), obj('order', 'product'))
  ```
- **`obj('name').field`** evaluates all fields, accesses via dot notation (cached per query execution):
  ```edg
  insert_order `INSERT INTO "order" (email, product) VALUES ($1, $2)`
    (obj('order').email, obj('order').product)
  ```
- `object:` works with batch inserts + `__values__` for bulk inserts using an object template

### Totals over everything seed generated
- `accum(source.field[, fn])` binds a running reduction over an object field or a seed query column, fed as the values are generated rather than read back from a dataset:
  ```edg
  object account {
    balance = uniform.float(1.0, 1000.0, 2)
  }

  let total_balance = accum(account.balance)
  let account_count = accum(account.balance, 'count')

  # Or straight off a seed query, no object needed
  let inline_total = accum(populate_account.balance)
  ```
- `fn` is `sum` (default), `count`, `min`, `max`, `mean`, `variance` or `stddev` - the reductions that hold fixed state, so no rows are kept. `median`, `percentile` and `distinct` can't stream and stay dataset aggregates
- It's a binding form: `let total = accum(account.balance)` is fine, `let total = 1 + accum(account.balance)` is an error
- The name reads as a plain number anywhere afterwards. A read taken mid-seed gives the running value, so put the query that reads it after the one that generates
- Keyed by object: two seed queries over the same object both feed it. Keyed by query: only that query feeds it. A query's column names come from its named args or its `INSERT INTO t (...)` list - a query with neither can't be accumulated over, and a name that's both an object and a seed query is an error
- Only seed feeds an accumulator; run reads the value frozen at the end of seed. `edg seed` and `edg run` are separate processes, so use `edg all` when a run query needs one - `edg run` alone warns and leaves it at zero

### Print (live aggregated stats)
- The `print` option evaluates expressions each iteration and displays aggregated values:
  ```edg
  get_user(print: ref_same('regions').name)
    `SELECT * FROM users WHERE region = $1`
    (ref_same('regions').name)
  ```
- Print expressions have access to the same context as args: `ref_same`, `ref`, `arg()`, `global()`, `local()`
- The compound form takes `{key: K, value: E, agg: A, series: value, window: D}` (use `expr` instead of `value` when there's no `key`)
- `agg` is an expr expression over `count`, `freq`, `min`, `max`, `avg`, `sum`, `p90`, `p95`, `p99` (e.g. `agg: string(int(min)) + '..' + string(int(max))`)
- Percentiles come from a ring of the last `--metrics-samples` (default 10000) numeric values, not from running totals, so `window` doesn't apply to them - it's measured in seconds, the ring in samples
- `window` aggregates over a sliding window instead of the whole run (e.g. `window: 30s`). The window is a ring of buckets one `--print-interval` wide (default `1s`), so it rounds to the nearest multiple of that interval, minimum one, maximum 3600
- A query's `rate` and its `window` are independent: `rate` sets how many samples land in each bucket (line smoothness), `window` sets the time span. Neither is derived from the `stats` block rate, which only applies to queries that don't set their own `rate`
- `series: value` plots one chart line per distinct value returned, at that value's per-second rate. Only meaningful on a `stats` query with `type: line`. Values stay categorical even when numeric, so the table shows a frequency breakdown
- A value that stops appearing is plotted as zero on the chart (lifetime values decide which series exist) but drops out of the stats table entirely once it ages out of the window. Frequency rows list at most 10 values
- Only applies to `run` section queries
- The `post_print` option works like `print` but evaluates **after** query execution, giving access to `result()`
- `result()` returns the first row of a SELECT result as a map (e.g. `result().column_name`)
- Use `post_print` when you need to observe query output (balances, counts, totals) in progress output

### Batch operations
- For seed operations with large row counts, use `exec_batch` with `count` (total rows) and `size` (rows per batch)
- Use `gen_batch(total, batchSize, pattern)` for generating batched values
- Use `batch(n)` for sequential indices. Don't write `batch(total / size)`: expr-lang divides as floats and the batch count truncates, so a total that's not a multiple of size silently seeds fewer rows than asked for. Prefer `count`/`size` on an `exec_batch` query, which trims the last batch to the remainder; where the index drives server-side `LIMIT`/`OFFSET` pagination, use `batch(ceil(total / size))`
- Use `ref_each('SQL')` to seed a child table from every row of a parent, instead of hand-rolled `LIMIT`/`OFFSET` pagination. The SQL form yields the selected values directly and takes no `.field` suffix (`ref_each('SELECT id FROM customer')`); pass a dataset as a bare name to get rows (`ref_each(fetch_customers).id`)
- Use `ref_cursor(query, size, cursor_col, repeat?)` for keyset-paginated iteration over large tables. Pages through results using `WHERE cursor_col > last_value ORDER BY cursor_col LIMIT size`, fetching one page at a time with constant memory. Works with `__values__` for multi-row INSERTs. Ideal when `ref_each()` would load too many rows into memory (e.g. 10M+ rows). Optional `repeat` count gives exact cardinality: each row is returned N times before advancing. Examples: `ref_cursor('SELECT id FROM customer ORDER BY id', 1000, 'id')`, `ref_cursor('SELECT id FROM customer ORDER BY id', 1000, 'id', 3)` (3 children per customer)
- Use `iter()` for a 1-based row counter within batch queries (resets per query)
- Use `uniq("expression")` to retry a generator until a unique value is produced (e.g., `uniq("gen('airlineairportiata')")` for unique IATA codes). Defaults to 100 retries; override with `uniq("expression", 500)`. The unquoted form `uniq(gen('email'))` works too - the compiler quotes call-shaped arguments - but quoting is the clearer spelling
- For composite uniqueness across columns, pass multiple expressions: `uniq("gen('firstname')", "gen('lastname')")[0]` and `...[1]`. Returns `[]any`; same-row calls with identical expressions return cached tuple
- Use `uniq_across('pool_name', "expression")` for cross-query uniqueness. Unlike `uniq()`, whose seen set covers only one pass of arg evaluation (the whole batch for a batch query, a single row for a non-batch `run` query), `uniq_across` shares a named pool that persists across all queries. In a non-batch `run` query `uniq_across` is the only form that de-duplicates across iterations. Use when values must be globally unique across tables (e.g., `uniq_across('emails', "gen('email')")` in both `users` and `admins` seeds). Supports composite tuples: `uniq_across('names', "gen('firstname')", "gen('lastname')")`, which is how to feed a compound `UNIQUE (a, b)` index - the pair is what must be unique, so the individual columns are free to repeat. The pool is shared by every worker in the run, so give the expression's range ~10% more values than the rows drawn from it, or the retries will start failing
- **`__values__` token (recommended)**: Use `__values__` in the query to generate a multi-row `VALUES` clause instead of driver-specific batch expansion (`unnest`/`JSON_TABLE`/`OPENJSON`). Produces `VALUES (v1, v2), (v3, v4), ...` - one INSERT per batch. Works with `exec_batch`/`query_batch` and also with `type: exec`/`query` when using batch-expanding args (`gen_batch()`, `batch()`, `ref_each()`, `ref_cursor()`). Works with pgx, mysql, mssql, spanner, sqlite, libsql, dsql. For Oracle, use `__values__(table(col1, col2))` to generate `INSERT ALL INTO table (cols) VALUES (...) ... SELECT 1 FROM DUAL`. Doesn't work with MongoDB, Cassandra, or Redis. Also supports upsert (`ON CONFLICT`/`ON DUPLICATE KEY`/`MERGE`) and update via CTE

### Trees (hierarchical and graph data)
- A `tree` block expands into one `seed` query per level (`{name}_level_{n}`), wiring each level's parent reference to the level above. Use it for org charts, category trees, nested comments, dependency graphs
- Required options: `levels` (row count per level), `id_column`, `parent_column`. Args must be named, and the `parent_column` must be among them. Its expression is a placeholder, conventionally `const(nil)`, because edg replaces it at every level
- `dag: true` lets a node reference a parent from any prior level, not just the one directly above
- `level_args` overrides args per level, keyed by level index: `{ level 0 { role: const('CEO') } }`
- Ids generated client-side (`seq_global`, `uuid_v7`) are the default and need no `type`
- **Ids generated by the database** (identity, `DEFAULT`, trigger) need `type: query` plus your driver's returning clause, so edg keeps the rows each level sends back for the next level to reference:
  ```edg
  tree org(levels: [1, 5, 15], id_column: id, parent_column: manager_id, type: query)
    `INSERT INTO employees (name, manager_id)
     __values__
     RETURNING id` (
    name: gen('name'),
    manager_id: const(nil)
  )
  ```
- Write the returning clause yourself - edg never parses the SQL to find one, because drivers differ (`RETURNING` on pgx, `OUTPUT INSERTED` on mssql, unsupported on mysql). edg validates the rows that come back instead, and fails at the level whose statement returned nothing or omitted the `id_column`
- `type: query` levels run single-worker; client-generated trees keep full batch parallelism

### Polymorphic associations (STI / MTI)
- A child row whose parent can live in more than one table, with a type column (discriminator) saying which. No dedicated syntax: generate the type first, then branch every dependent column on it with `cond()` and `arg('type_column')`. The branch reads the value already generated for the row, so type and foreign key can never disagree
- **STI** is one `*_type` plus one `*_id` column. The database can't enforce a foreign key, so index `(type, id)` for lookups:
  ```edg
  populate_comment(type: exec_batch, count: comments, size: batch_size)
    `INSERT INTO comment (commentable_type, commentable_id, body)
     __values__` (
    commentable_type: uniform.set(['post', 'video'], [70, 30]),
    commentable_id: cond(arg('commentable_type') == 'post', ref('populate_post').id, ref('populate_video').id),
    body: gen('loremipsumsentence:12')
  )
  ```
- **MTI** is one `*_type` plus one nullable foreign key per parent. `nil` reaches the database as `NULL`, and a CHECK constraint enforces the exclusive arc:
  ```edg
  populate_reaction(type: exec_batch, count: reactions, size: batch_size)
    `INSERT INTO reaction (target_type, post_id, video_id)
     __values__` (
    target_type: uniform.set(['post', 'video'], [70, 30]),
    post_id: cond(arg('target_type') == 'post', ref('populate_post').id, nil),
    video_id: cond(arg('target_type') == 'video', ref('populate_video').id, nil)
  )
  ```
- Weights on the type set the parent mix directly (70% posts here), independent of how many rows each parent table holds. A `UNION ALL` over both parents would tie the mix to row counts instead
- For three or more parents, nest the `cond()` calls and extend the weights
- `ref('populate_post')` reads the rows an earlier seed query generated, so parents need no `SELECT` round-trip. Seed the parents before the children
- Never call `ref()` twice for the same parent within a row: each call picks a fresh row, so the columns disagree. Reuse the value already generated with `arg('column_name')`

### Transactions
- Group related `run` queries into an explicit `BEGIN/COMMIT` block using `transaction`:
  ```edg
  run {
    transaction transfer {
      let amount = gen('number:1,100')
      read_source `SELECT id, balance FROM account WHERE id = $1`
        (ref_diff('fetch_accounts').id)
      debit_source `UPDATE accounts SET balance = balance - $2 WHERE id = $1`
        (ref_same('read_source').id, local('amount'))
      credit_target `UPDATE accounts SET balance = balance + $2 WHERE id = $1`
        (ref_same('fetch_accounts').id, local('amount'))
    }
  }
  ```
- Use `let` inside transactions for scoped variables evaluated once at transaction start, accessible via `local('name')`
- Use `rollback_if` between queries for conditional early rollback:
  ```edg
  rollback_if ref_same('read_source').balance < local('amount')
  ```
- `rollback_if` must evaluate to a boolean
- Local names must not collide with query names in the same transaction

### Query-scoped locals
- `let` bindings can appear on standalone queries (outside transactions), placed between the SQL template and args
- Evaluated per row before args; available to subsequent bindings and args via `local('name')`
- Useful when a `ref`/`ref_weighted` result is needed in multiple args - bind once, access fields:
  ```edg
  populate_rides(count: 1000, size: 100)
    `INSERT INTO rides (pickup_lat, distance_km) __values__`
    let city = ref_weighted('data.cities', [556, 278, 139, 27])
    let dist = lognorm.float(local('city').dist_mu, local('city').dist_sigma, local('city').dist_min, local('city').dist_max, 2)
    (
      pickup_lat: uniform.int(local('city').pickup_lat_min, local('city').pickup_lat_max),
      distance_km: local('dist'),
    )
  ```
- Bindings evaluate in declaration order, so later bindings can reference earlier ones
- Each row gets its own evaluation - `ref`/`ref_weighted` returns a fresh row per data row
- Ref objects with array properties (e.g. `hour_weights: [2, 1, 1, ...]`) can be accessed via dot notation: `local('city').hour_weights`
- Conditional rollbacks aren't errors, the worker continues to the next iteration
- Multiple `rollback_if` elements can be placed at different points in the transaction
- Batch types (`exec_batch`, `query_batch`) can't be used inside a transaction
- `prepared: true` can't be used inside a transaction
- Transactions appear in a separate TRANSACTION stats section (with COMMITS, ROLLBACKS, ERRORS columns)
- Use `weights` to weight transactions against standalone queries (reference by transaction name)

### Conditionals (if/then/else and match/when/default)
- `if/then/else` for binary branching based on a boolean expression
- `match/when/default` for multi-way dispatch
- **Let in branches** - use `let` inside conditional branches to set variables that persist for the rest of the transaction. DSL syntax:
  ```edg
  if ref_same('read_buyer').market == 'uk' {
    let tax_rate = 0.20
    let currency = 'GBP'
  } else {
    let tax_rate = 0.10
    let currency = 'USD'
  }
  insert_order `INSERT INTO order_log (customer_id, tax, currency)
    VALUES ($1::UUID, $2::FLOAT, $3::STRING)` (local('tax_rate'), local('currency'))
  ```
- Branch locals are cleared at the end of the transaction or run iteration
- Both work inside transactions and as standalone run items
- `else` and `default` are optional
- Special naked entries: `noop` (do nothing) and `rollback` (roll back transaction, only inside transactions)
- Conditionals can be nested
- The `if` condition must evaluate to boolean; `match` and `eq` values are compared as strings
- Standalone conditionals can't be used with `weights`
- Example files: `examples/conditional_if/`, `examples/conditional_match/`

### Workers
- Use the `workers` section for background maintenance queries that run on a fixed schedule alongside the main workload
- Each worker is a regular query with either a `rate` option (recurring) or a `delay` option (one-shot)
- Rate format is `times/interval` (e.g. `1/10s` = once every 10 seconds, `3/1m` = 3 times per minute)
- Executions are evenly spaced: `3/1m` fires every 20 seconds
- A worker with `delay` instead of `rate` executes once after the specified duration, then stops. Useful for mid-run schema changes or one-shot maintenance
- A worker must specify either `rate` or `delay`, not both
- Workers support all query options: `type`, `args`, `prepared`, `object`, `ignore`, `request_timeout`, etc.
- Each worker runs in its own goroutine with its own environment
- Worker results appear in stats, Prometheus metrics, and expectations (unless `ignore: true`)
- In staged mode, workers run for the entire duration across all stages
- Example use cases: lease reapers, stats refreshers, cache warmers, periodic cleanup, mid-run schema changes
  ```edg
  workers {
    reap_expired_leases(rate: 1/5s) `UPDATE runs
      SET status = 'pending', worker_id = NULL
      WHERE status = 'claimed' AND lease_expires_at < now()`

    refresh_counts(rate: 3/1m) `SELECT count(*) AS total FROM events`

    add_index(delay: 30s) `CREATE INDEX IF NOT EXISTS idx_status ON orders (status)`
  }
  ```

### Stats
- Use the `stats` section for periodic observability queries that run at a fixed rate alongside the main workload
- The block takes a required `rate` option: `stats (rate: 1/5s) { ... }`
- Queries sharing the block rate run **sequentially** in a single goroutine (one tick = all queries in order)
- Individual queries can override with their own `rate`: `slow_check(rate: 1/30s) \`SQL\``
- Queries with a per-query rate get their own goroutine and ticker
- By default stats queries are hidden from the progress table and TUI table/graph (`include: false`). Set `include: true` to show them. Print Values (from `post_print`) always appear regardless.
- Stats queries support all query options including `post_print`, `print`, `type`, `ignore`, etc.
- In staged mode, stats run for the entire duration across all stages
- Use stats instead of putting observability queries in `run` with weights - stats don't compete with workload queries
- `type: bar` on a stats query renders the print values as a live frequency distribution in the TUI; `type: line` (default) plots them over time
- `type: gauge` draws one bar per print expression, sized by its latest value - use it for current-state numbers (replica counts, queue depths) where the bars should rise and fall with the metric. Don't use `type: bar` for these: it counts how often each distinct value was seen, so numeric metrics render as equal-height bars that only ever grow:
  ```edg
  stats (rate: 1/5s) {
    ranges (
      type:       gauge,
      post_print: { key: 'under',       value: result().under },
      post_print: { key: 'unavailable', value: result().unavailable }
    ) `SELECT
        sum(under_replicated_ranges)::INT8 AS under,
        sum(unavailable_ranges)::INT8 AS unavailable
      FROM system.replication_stats`
  }
  ```
  All gauge bars share one y-axis, so split metrics with very different magnitudes across separate stats nodes
- `type: none` draws no chart at all. The query still runs and still contributes its print values (and any `agg`) to the stats table, but earns no page in the chart rotation. Use it for metrics that read better as a number than a shape - a count that's almost always zero, or an invariant you only care about breaching - so they stop costing a page to arrow past:
  ```edg
  stats (rate: 1/5s) {
    overdrawn (
      type:       none,
      post_print: { key: 'accounts', value: result().num, agg: 'peak ' + string(int(max)) }
    ) `SELECT COUNT(*) AS num FROM account WHERE balance < 0`
  }
  ```
  A block whose queries are all `none` still reaches the Stats view - the table is the point. Note the table shows every stats query on every page, so a `none` query is visible no matter which chart you are paged to
- `layout` on the **block** controls how its queries share the TUI Stats view: `page` (default, one query per page, arrow keys to move), `merge` (all queries in one chart on shared axes), `split` (each query's chart side-by-side, all on one shared scale):
  ```edg
  stats (rate: 1/5s, layout: split) {
    node   (type: gauge, post_print: { key: 'under',  value: result().under })      `...`
    voters (type: gauge, post_print: { key: 'voters', value: result().min_voters }) `...`
  }
  ```
  - Use `split` when the metrics need their own charts but still have to be read against each other - every chart on the page is drawn to the same scale, so one peaking at 3 next to one peaking at 1700 reads as the smaller thing it's
  - Use `merge` only when the metrics are directly comparable. It requires every query in the block to have the same chart type, else the config fails to parse. Merged labels are prefixed with the query name (`node/under`)
  - `split` falls back to paging when the terminal can't give each chart ~24 columns
  - Put metrics orders of magnitude apart in **separate blocks**, or use `layout: page` - sharing a scale squashes the smaller one either way
  - `layout` applies within a block: separate blocks stay separate pages, so put queries in one block to see them together
- `smooth` on the **block** controls how its charts turn samples into a line, overriding the run's `--chart-smoothing` (default `avg`):
  ```edg
  stats (rate: 1/1s, smooth: none) {
    retries (post_print: { key: 'retries', value: result().retries }) `...`
  }
  ```
  - `avg` averages each point with its neighbours over five print intervals, which is what stops a per-second rate reading as a sawtooth
  - `max` plots each bucket's peak unsmoothed - use it when the spike is the point
  - `none` plots the samples raw
  - a duration such as `10s` averages as `avg` over the window you name
  - The window is centred, so a spike stays where it happened. Percentile charts keep their peaks regardless: smoothing joins the bucket maxima rather than averaging them away
- To chart how a categorical mix shifts over time (rolling upgrades, node drains), use `type: line` with `series: value` and poll fast:
  ```edg
  stats (rate: 20 / 1s) {
    node (type: line) (
      post_print: { key: 'node', value: result().node_id, series: value, window: 5s }
    ) `SHOW node_id`
  }
  ```
  ```edg
  stats (rate: 1/5s) {
    read_stats(
      post_print: { key: 'total_mb',    value: to_mb(result().total_mb) },
      post_print: { key: 'old_mvcc_mb', value: to_mb(result().old_mvcc_mb) }
    ) `SELECT
        round(sum(range_size_mb)::DECIMAL, 2) AS total_mb,
        round(sum(range_size_mb - ((span_stats->>'live_bytes')::DECIMAL / 1048576))::DECIMAL, 2) AS old_mvcc_mb
      FROM [SHOW RANGES WITH TABLES, DETAILS]
      GROUP BY table_name
      ORDER BY old_mvcc_mb DESC`
  }
  ```

### Queries block (definitions and groups)
- The `queries` block holds **definitions, not work**: nothing in it runs where it's written. A name followed by `{` is a **group** - an ordered set run start to finish on one worker. Any other name is a **single reusable query**. Both are called the same two ways: a **call site** names one with `query:` (anywhere a query goes - `up`, `seed`, `deseed`, `down`, `init`, `run`, `workers`; `stats` takes a single only, since a stats query is one gauge polled on a rate), and a **stage boundary** names one with `before:` or `after:`
- **Where a definition runs decides whether it's measured, not what it is.** At a boundary nothing reports - no row, no chart, no expectation handle - and nothing else runs while it does, so that's where the work that sets a measurement up or clears it away goes: add an index, backfill a column, turn a setting on, check a precondition holds. It's the only place that can change the database *between* two measurements. In a lane everything reports, group or not
- Reach for it when the user wants to measure the *effect of a change* on a workload - "how much does this index help", "what does this setting cost" - rather than compare two things side by side. One table, one seed, two measurements of it:
  ```edg
  queries {
    add_index {
      create(type: exec) `CREATE INDEX idx_event_category ON event (category)`
    }
  }

  stages(isolate: true) {
    baseline(workers: 8, duration: 2m)
    indexed(workers: 8, duration: 2m, before: add_index, settle: 30s)
  }

  run {
    lookup(type: query) `SELECT id, payload FROM event WHERE category = $1::INT` (gen('number:1,50'))
  }

  expect {
    index_halves_the_tail  indexed.lookup.p99 < baseline.lookup.p99 / 2
  }
  ```
- A single definition needs a body and a name. Braces mean "a sequence", not "something a stage can call": one statement at a boundary is a single, written without them (`drop_index(type: exec) \`DROP INDEX ...\`` then `after: drop_index`)
- `query: name` on any query takes that definition's statement and shape. The call site keeps its own name - that name is the stats row, the expectation handle and the isolate prefix:
  ```edg
  queries {
    purge(type: exec) `DELETE FROM events WHERE created_at < now() - INTERVAL '30 days' LIMIT 1000`
  }

  run {
    churn(query: purge, helper: true, until: affected() < 1000)
  }
  ```
- A call site **inherits** `query`, `type`, `object`, `args`, `count`, `size`, `batch_format`, `prepared`, `locals`, `assert`, `rollback_if`, `print`, `post_print`, `retries`, `request_timeout`, `wait` - and wins wherever it sets one itself
- `until`, `until_timeout`, `helper`, `ignore`, `chart_type` and `workers` are **call-site only**: a definition carrying one is an error, since it would apply to every call site at once. A group's queries are call sites themselves, so they carry their own `until` and `until_timeout`
- A call site switching `type` to a batch form must bring its own `count` and `size` - the inherited ones were written for a query of a different shape. A definition may name another definition; a cycle is an error, and so is a group naming a group
- A call site naming a **group** runs that group's queries in order where the call site sits. Nothing is inherited - there's no statement to inherit - so an option describing a statement (`type`, `object`, `args`, `count`, `size`, `batch_format`, `prepared`, `assert`, `rollback_if`, `retries`, `request_timeout`, `locals`, `print`, `post_print`, `workers`) is an error there. The call site owns its name plus `until`, `helper`, `ignore` and `wait`:
  ```edg
  run {
    housekeeping(query: compact, helper: true)
  }
  ```
- Its queries report as `call_site.query` (`housekeeping.purge`), one level below the lane prefix if there is one, and the call site has **no row of its own** - a row for the sequence beside rows for its queries would double-count the work in the table's total. Two `until`s can be in play and each means what it means there: one on a group query drains that query, one on the call site ends the lane
- A group is **not a transaction**. Nothing rolls back the statements that already succeeded - use a `transaction` block where that's what the user wants
- A group is **up-shaped, not run-shaped**: its queries run in declaration order, on one worker, each exactly once; nothing is weighted, random or concurrent. A query that fails stops the run, because the stage behind it was going to measure a world the group never finished building
- A group query may carry `until`, where it repeats until the predicate holds and the group then moves on to the next query. That's what makes a batched backfill expressible as a group rather than as one statement that has to do the whole job at once:
  ```edg
  queries {
    add_index_and_backfill {
      create(type: exec) `CREATE INDEX CONCURRENTLY idx_event_category ON event (category)`
      backfill(type: exec, until: affected() < 1000) `UPDATE event SET bucket = category % 10 WHERE bucket IS NULL LIMIT 1000`
      refresh(type: exec) `ANALYZE event`
    }
  }
  ```
- `until` means something **smaller** in a group than in a `run` block. On a run item it ends the lane, and the stage ends once every lane carrying one has stopped. In a group there is no lane: the query just stops repeating. `affected()` behaves the same in both
- `until_timeout` caps that repeat, and is **group-only** - a group is the only place a predicate repeats a query rather than ending a lane. It needs an `until` to bound, and the give-up is reported as an **error on the query's own row**, not a success, so `ERRORS` counts the misses while the percentiles cover only the iterations that found something. Pair it with `wait` to pace the loop. Reach for both when the user describes waiting for something to *appear* - a replica catching up, an async job landing, a row becoming visible - rather than draining something that already exists:
  ```edg
  queries {
    ryw {
      write(type: query) `INSERT INTO probe (id) VALUES ($1) RETURNING id` (uuid_v4())
      poll(type: query, until: affected() > 0, until_timeout: 30s, wait: 5ms) `SELECT id FROM probe WHERE id = $1` (ref_same('write').id)
    }
  }
  ```
- Without `until_timeout` an unsatisfiable predicate keeps the query going: in a lane until the stage's `duration` ends it, at a boundary until the run does, since a boundary runs outside the stage clock. Either way the iterations stop coming and nothing distinguishes a slow success from one that never came
- `elapsed('name')` reports the milliseconds since a named group query in this iteration finished, for `print`/`post_print`: `post_print: { key: 'lag_ms', value: elapsed('write') }`. Measures from where that query ended, not from where the group started, so a lag figure excludes the write's own commit. Cleared between iterations. A keyed `post_print` also reports percentiles, so the lag has a tail figure: `agg: p99` on the display, `lag.poll.lag_ms.p99` in an `expect` block
- `helper` is rejected on a group query - it exists to keep a run item out of the implicit mix, and a group query was never in one
- A stage calls either kind with `before: name` - a group where the change takes several statements, a single where it takes one. It belongs on the **stage**, not on one of its groups: lanes all start together, so there is one boundary between them. A single at a boundary runs once and can't carry `until` (call-site only), so wrap it in braces to drain there
- `after: name` is the other boundary, run once the stage's lanes have drained, and follows every rule `before` does. Use it for the change a stage *makes* rather than the one it measures - revert an index, reset a setting, clean up what the stage wrote: `indexed(duration: 2m, before: add_index, after: drop_index)`. Mostly it's the next stage's `before` written from the left, so prefer whichever names the stage the change belongs to; it's the only option on the **last stage**, where no later `before` exists, and for a stage that **reverts itself**. It runs however the stage ended (`duration` or `until`) and is skipped when the stage failed. There is no `after` counterpart to `settle` - nothing is measured after the lanes drain
- The group runs **outside the stage's own clock**, between the previous stage's workers exiting and this stage's starting, so a ten-minute backfill doesn't eat a two-minute measurement window - and it has the database to itself while it runs
- Give the stage that follows a group a `settle:` window. DDL routinely returns before its effect lands - a CockroachDB backfill continues in the background, nothing has re-planned, the new index's pages are cold - and without one those seconds land in the p99 the comparison turns on. `edg doctor` warns on a group stage that declares no settle
- `settle` is **additive**, not carved out of `duration`: `duration: 2m, settle: 30s` runs load for 2m30s and reports the last 2m, so `duration` always means measured time. Load runs throughout the window and only its results are discarded - that's what warms the cache, which a sleep wouldn't. Row QPS is measured first result to last, so a discarded window doesn't dilute it
- Settle for at least as long as any `ramp_duration` on the stage, or the measurement starts at partial concurrency. `settle` belongs on the **stage**, never a group - lanes share the window. A stage carrying `until` won't end inside its settle window: a predicate holding early is held back until the window closes, since stopping mid-settle would report an empty row. Not supported on cluster runs, which can't call groups anyway
- At a boundary, group progress is logged (`group`, `group query drained` with its iteration count, `group done` with elapsed) rather than charted, and nothing appears in the stats tables. Called from a lane the same queries report as rows
- Definition names must be unique and non-empty; query names must be unique within their group, though two groups may each declare a query of the same name. A `before`, `after` or `query:` naming something that isn't declared is an error
- `queries` is merged by `include`, alongside `stages`; neither is namespaced by `import`

**Isolating stage stats:**
- Without `isolate`, every stage's work for a given query merges into one row, which is what a warmup/ramp/sustain/cooldown run wants: one p99 per query, not four. That is still the default
- `stages(isolate: true)` gives each stage its own stats namespace, so a query run in stage `baseline` reports as `baseline.lookup` and an expectation addresses it the same way. That's what makes a before/after comparison expressible at all
- It composes with groups: a grouped stage in an isolated block reports `stage.group.query`, addressed as `indexed.customers.lookup.p99`
- Declared on the **block**, not on each stage. Half-isolated output - one stage namespaced, the rest pooled into a bare row - reads as a bug whichever way round it happens
- An isolated stage name occupies a name of its own alongside globals, run items, group names and the built-in expectation metrics. edg rejects a config where one would shadow another, and rejects two isolated stages sharing a name
- Each row's QPS is measured over the window that row was active, not over the whole run, so a stage that did 1000 qps for its third of the run reports 1000 rather than 333
- **What a group can't fix**: the stage after it always runs second, with a warmer cache and a larger table. `settle` handles the transient the group leaves behind; nothing handles the order, because the change has to happen between the two measurements. The residual always flatters the second stage, so read a confirmed improvement as real and a marginal one as unproven - and where the margin is the point, run the config again with the stages the other way round
- Prefer this over the twin-table pattern (two tables, one indexed, both queried concurrently) when the question is about a real table. Twin tables cost twice the schema and twice the data, and the two variants compete for the same buffer cache

### Stages
- Define sequential workload phases with different worker counts and durations:
  ```edg
  stages {
    ramp(workers: 1, duration: 10s, weights: { check_balance: 90, credit_account: 5, make_transfer: 5 })
    steady(workers: 10, duration: 30s, qps: ramp(10, 100, 10s))
  }
  ```
- Each stage is named by its identifier and takes `workers` and `duration`, plus optional `ramp_duration`, `qps`, `weights`, and `before`
- `before: group_name` runs a [group](#queries-block-definitions-and-groups) once at the stage's boundary, before its lanes start - how a run changes the database between the stage that measured the old shape and the stage that measures the new one
- The block itself takes one option, `isolate`, which gives each stage its own stats namespace. See *Hooks*
- `qps` accepts a static integer (e.g. `qps: 1000`), `ramp(start, end, duration)` to move QPS linearly from `start` to `end` (e.g. `qps: ramp(10, 1000, 60s)` ramps from 10 to 1,000 QPS over 60 seconds), or `signal('name', peak: N)` to follow a signal buffer
- `end` may be lower than `start`, which winds a stage down (e.g. `qps: ramp(900, 40, 90m)`). The ramp occupies the *first* `duration` of the stage and `end` is held for whatever remains, so `ramp()` is a transition into a stage, not a shape spanning it - use `signal()` for a rate that varies across the whole stage
- Because the end value is held, a ramp much shorter than its stage leaves the run flat: `between_cuts(duration: 24h, qps: ramp(3, 25, 20m))` is a constant 25 qps for 23h40m of its 24h. A workload meant to peak needs several stages, one per leg of the curve. `edg doctor` reports any ramp finishing in under 5% of its stage
- `qps: signal('name', peak: N)` drives the rate limiter from a pre-computed signal buffer, so one declaration can shape both the load and the data. The buffer is normalised, not read raw: its maximum maps to `peak` QPS. `peak` is required and must be positive, and `signal()` can't be combined with `ramp()`:
  ```edg
  sim(period: '24h', in: '20m', from: '2024-06-03T00:00:00Z')

  signal workday(from: '2024-06-03T00:00:00Z', to: '2024-06-04T00:00:00Z', interval: '5m') {
    cond(i / 12.0 >= 7 && i / 12.0 < 19, 0.05 + 0.95 * pow(sin(pi * (i / 12.0 - 7) / 12), 2), 0.05)
  }

  stages {
    day(workers: 100, duration: 24h, qps: signal('workday', peak: 2000))
  }
  ```
- The signal named by `qps: signal(...)` can be one of the ten edg bundles (`signal('edg-staircase', peak: 1000)`) rather than one the config declares - see *Bundled shapes*
- Buffer position for `qps: signal()` is measured from the start of the **run**, not the start of the stage, so consecutive stages carve up one curve instead of each replaying it from the beginning. Two indexing rules, in order: (1) with a `sim` block and a signal that declares an `interval`, the buffer advances one step per `interval` of *simulated* time and wraps at the end; (2) otherwise it stretches across the whole run. The run starts at buffer index 0 unless both `sim` and the signal declare a `from`, in which case the run joins the curve where the sim clock starts
- Values between buffer points are linearly interpolated, negative values clamp to zero, and the rate is floored at 1 QPS (a rate limiter at 0 blocks forever and would stall the stage). A signal whose maximum isn't positive is a load-time error. Set workers high enough to sustain `peak`, or the pool saturates and the curve flattens at the top
- `ramp_duration` controls worker staggering: for stages without `qps`, workers are spawned incrementally over the ramp period; for stages with a static `qps`, all workers start immediately and QPS increases linearly. `ramp_duration` is independent of `qps: ramp()`. Must be less than `duration`
- When a stage defines `weights`, workers in that stage use those weights instead of the top-level `weights` block
- Workers (background queries) run for the entire duration across all stages, unaffected by per-stage weights
- When `stages` is defined, the `-w` and `-d` CLI flags are ignored
- Stage sizing can come from a `let` binding, including one fed by `env_nil()`, so the same file can be run at different sizes without editing it:
  ```edg
  let workers = int(coalesce(env_nil('WORKERS'), 8))

  stages {
    steady(workers: workers, duration: 10m)
  }
  ```

### Stage groups
- Stages run one after another. A **group** block after a stage's options splits it into lanes that run *at the same time*, each with its own worker count, rate, ramp and query mix:
  ```edg
  stages {
    warmup(duration: 1m) {
      customers(workers: 2, weights: { check_balance: 100 })
    }

    peak(duration: 10m) {
      customers(workers: 50, ramp_duration: 30s, weights: { check_balance: 70, make_transfer: 30 })
      analysts(workers: 4, qps: 20, weights: { daily_report: 100 })
      reaper(workers: 1, qps: 1, weights: { expire_holds: 100 })
    }
  }
  ```
- Reach for groups when the user describes more than one class of client against one database - OLTP alongside reporting, several tenant tiers, a background job beside the main workload. Each lane's rate limiter is its own, so a slow analytical query can't consume the OLTP budget, which a single pool and one `weights` map can't express
- A group takes every stage option **except `duration`**, which the enclosing stage owns: `workers` (default 1), `qps` in all three forms (literal, `ramp()`, `signal()`), `ramp_duration` (must be less than the stage's `duration`), and `weights` (falls back to the top-level `weights` when omitted)
- A stage that declares groups must not also declare `workers`, `qps`, `ramp_duration` or `weights`: those describe the single lane an ungrouped stage runs as, and groups replace it with several. Declaring both is a load-time error
- Results are reported as `group.query` (`customers.check_balance`), so the same query run by two lanes keeps two independent sets of counts, latencies and error rates. Expectations address the identical name:
  ```edg
  expect {
    oltp_is_fast    customers.check_balance.p99 < 10
    reports_finish  analysts.daily_report.p99 < 2000
  }
  ```
- A group name therefore occupies a name of its own alongside globals, run items and the built-in expectation metrics (`error_rate`, `tpm`, ...), and edg rejects a config where it would shadow one. Group names must be unique within a stage and can't be empty; groups can't nest
- Worker ramping carries across stages **by group name**: the `customers` lane in `peak` ramps from what `customers` was running in `warmup`, not from one and not from some other lane's count. A group appearing for the first time in a later stage ramps from one
- A stage with no group block is a single unnamed lane, exactly as before, and its rows stay unqualified. Prefer that when there's only one class of client - groups buy nothing and cost a level of naming
- The peak concurrency of a grouped stage is the **sum** of its lanes' worker counts, which is what the connection pool has to cover. Size `--pool-size` against that sum, not against the largest lane

### Run until a predicate holds (drain loops)
- `until` is a boolean expression on a **run** query or transaction, evaluated after each execution. Once it holds, that lane stops; the stage ends when every lane carrying an `until` has stopped. The stage's `duration` stays as a cap
- `affected()` is the count the predicate almost always tests: rows affected for an `exec`, rows returned for a `query`, summed across the arg sets and batches one query expands into. Drivers that can't report a count (Cassandra, Redis, and a transaction's queued statements) give `-1`
- `helper: true` keeps a run item **out of the implicit mix**. Without it, a stage with no weights runs every run item in turn and a weighted stage picks one at random, so a drain query sharing the section with ordinary traffic would be interleaved with it and drain at 1/N the rate. A helper runs only where a stage's weights name it
- Reach for this when the user describes work that finishes rather than work that runs for a fixed time: purging old rows, backfilling a new column, draining a queue, migrating in chunks. The shape is always "repeat a statement that touches at most N rows until it comes back short":
  ```edg
  run {
    purge_batch(type: exec, helper: true, until: affected() < 1000)
      `DELETE FROM events WHERE id IN (
         SELECT id FROM events WHERE created_at < now() - INTERVAL '30 days' LIMIT 1000)`

    read_order(type: query) `SELECT * FROM orders WHERE id = $1` (ref('seed_orders').id)
  }

  stages {
    backfill(duration: 1h) {
      drain(workers: 1, weights: { purge_batch: 100 })
      traffic(workers: 50, weights: { read_order: 100 })
    }
  }
  ```
- Write the predicate **bare**, like `assert` and `rollback_if`. `until: "affected() < 1000"` is a string literal and fails to compile with "expected bool, but got string"
- A lane whose weights can draw an `until` item is *primary*; one that can't is *background*. The stage ends when every primary lane has fired and cancels the background lanes with it - so the `traffic` lane above measures the latency the backfill causes and stops when there's no backfill left to measure. Two primary lanes in one stage each run to completion, so parallel drains don't cut each other short
- `helper` is rejected outside a `run` block, `until` outside a `run` block or a [group](#queries-block-definitions-and-groups), and both on a query nested inside a transaction. Put them on the transaction, whose `affected()` then covers every statement it ran:
  ```edg
  run {
    transaction drain(helper: true, until: affected() < 1000) {
      purge_events(type: exec) `DELETE FROM events WHERE id IN (SELECT id FROM events WHERE ts < $1 LIMIT 1000)` (cutoff)
      purge_index(type: exec)  `DELETE FROM event_index WHERE event_id NOT IN (SELECT id FROM events)`
    }
  }
  ```
- `edg doctor` warns about a helper no weights block ever names: nothing can schedule it, so it never runs
- Without stages there's no lane to end, so a predicate that holds ends the run, capped by `--duration`

### Per-run environment
- `env('NAME')` errors when `NAME` is unset; `env_nil('NAME')` returns nil, so pair it with `coalesce()` to supply a default
- Both resolve against the `--env` / `--env-file` values first and the OS environment second, so a config can be parameterised per invocation:
  ```sh
  edg run --config workload.edg --url "$URL" -e WORKERS=32 -e SHAPE_AMP=0.9
  ```
- `--env` is repeatable rather than comma-separated, so a value containing a comma survives. An explicit `--env` beats `--env-file`
- The same flags work on `edg jobs submit` and `edg cluster submit`, where they matter more: there the process evaluating the config is a server or agent whose own environment was fixed at deploy time, so without them every `coalesce(env_nil('...'), default)` falls back to its default
- Job env only affects `env()`/`env_nil()` during expression evaluation; it never changes the receiving process's own environment. On a cluster it's stored in the coordination database in plaintext - use it for parameters, not secrets

### Inspecting a run before teardown
- `edg all` runs `deseed` and `down` the moment the run finishes, so by the time the summary prints the data is gone. `--pause` holds the process in between:
  ```sh
  edg all --config workload.edg --url "$URL" --pause
  ```
- Press enter or ctrl+c to carry on; teardown then runs as usual, from a fresh context, so resuming with ctrl+c doesn't skip it
- The pause also ends when standard input does, so redirecting stdin from `/dev/null` tears down immediately rather than hanging a pipeline. A config with no `deseed` and no `down` never prompts, since the summary is already printed and nothing is waiting to remove it
- A multi-target `all` takes the same flag, pausing once before every target is torn down. Suggest `--pause` whenever the user wants to query the data themselves after a run, instead of telling them to drop the teardown sections from the config
- Under `--tui` there is no prompt: the TUI holds its final frame with the clock frozen, and the status bar reads `[Enter/q] Deseed and down`. That pairing is what to suggest for screenshots of a finished run. It holds with no `deseed` and no `down` too, reading `[Enter/q] Exit` instead
- The side-by-side TUI pauses the same way, so a multi-target `edg all --pause --tui` holds its comparison on screen once every target has finished, pausing once before all of them are torn down
- `run` takes `--pause` too, but it tears nothing down, so there it only holds the TUI's final frame and needs `--tui`; the status bar reads `[Enter/q] Exit`. Without `--tui` it warns and does nothing. Suggest it for a step-by-step lifecycle (`up`/`seed`, then `run`, then `deseed`/`down` by hand) where the user wants to read the charts before moving on

### Terminal output
- `--overwrite` (env `EDG_OVERWRITE_STATS`) redraws the progress table in place instead of appending a block per tick. Suggest it for a long run watched live; leave it off when the output is piped to a file or read in CI, where the scrollback *is* the record
- `--no-color` (env `EDG_NO_COLOR`) drops ANSI colour, for logs and CI
- `--x-axis clock` (env `EDG_X_AXIS`) labels TUI charts with wall-clock time rather than elapsed-from-`00:00:00`, which is what you want when lining a run up against a Grafana dashboard or an incident timeline. Default is `start`
- `--metrics-samples` (default `10000`) bounds the ring of latency samples behind p90/p95/p99. Counts and QPS are always exact; only the percentiles see the window

### Temporal patterns
- Use `global_iter()` with math functions and globals to make generated data change shape over a workload's lifetime
- Estimate total iterations: `total_iterations = workers * duration_seconds / avg_latency_seconds`
- Define `total_iters` (or similar) as a global so expressions can normalize `global_iter()` to a 0–1 progress ratio
- Common patterns:
  - **Zipf skew drift**: `zipf.int(initial_skew + (final_skew - initial_skew) * global_iter() / total_iters, 1, max)`
  - **Logarithmic growth**: `floor(base * (1.0 + log(1.0 + global_iter() / 1000.0)) * 100.0) / 100.0`
  - **Sine wave seasonality**: `floor(abs(base + 0.5 * sqrt(global_iter()) + amplitude * sin(2.0 * pi * global_iter() / period)))`
  - **Periodic spikes**: `pow(cos(pi * mod(global_iter(), interval) / interval), 2.0) * scale`
  - **Bounded drift (arctan saturation)**: `base + (2.0 * atan(sqrt(global_iter()) / 100.0) / pi) * max_drift + noise`
- For periodic patterns, set the period relative to estimated total iterations (e.g., `period = total_iterations / 2` for 2 visible cycles)

### Ignore
- Setting `ignore: true` on a query, transaction, or worker hides it from progress output, summary table, Prometheus metrics, and expectations
- The query still executes normally; only stats collection is suppressed
- When a transaction is ignored, all its inner queries are also ignored
- Individual queries inside a non-ignored transaction can be ignored independently
- Use for helper queries whose latency isn't meaningful to the benchmark (e.g. setup reads, cache refreshes)
  ```edg
  run {
    refresh_cache(ignore: true) `SELECT id, name FROM product`
  }
  ```

### Downtime
- Every run measures how long its database was uncontactable and reports it without any configuration: a `DOWNTIME` column plus a `TOTAL` row in the progress and summary tables, a `Downtime:` line in the summary, a Downtime page in the TUI (last page of the Stats view), and the `edg_target_up` / `edg_target_downtime_seconds` / `edg_target_outages` / `edg_target_stalled` Prometheus metrics
- Only unreachability counts. A constraint violation, serialization failure or syntax error means the database answered, so none register; connection failures, `driver.ErrBadConn`, and server-shutdown codes (PostgreSQL `08*`/`57P0x`, MySQL `1053`/`2006`/`2013`, Cassandra `Unavailable`, Redis `LOADING`/`CLUSTERDOWN`) do. A cancelled query never counts - that's the run shutting down
- Two observers feed one figure: the workload's own attempts, and a prober pinging once a second on a fixed clock. The prober is what makes it trustworthy, because a real outage is exactly when workers block on hung connections and stop producing results
- A query's `DOWNTIME` cell comes from that query's own attempts; the `TOTAL` row is the target-level union. They differ on purpose - one query's cell being higher than the rest means that query is struggling, not that the database went away. Never sum the cells: two queries failing through one outage each record it
- A trailing `*` means the outage is still open (`9s*` = down for 9s and counting)
- Flags: `--downtime-probe` (default `1s`, `0` disables the prober), `--downtime-min` (default `1s`, discards blips shorter than itself so a transient error doesn't become an outage), `--downtime-timeouts` (default `true`, counts a request timeout as downtime), `--downtime-stall` (default `10s`, `0` off)
- `--downtime-stall` catches the outage that raises no errors at all: nothing is failing, nothing is coming back either - a wedged socket, or a primary that acknowledges no commits. It's a **floor**, not the threshold: the real threshold is the larger of it and four times the worst gap between results seen while the stream was healthy, so a slow workload isn't called down for most of every interval. Turn it off for a config with deliberate quiet periods, like a single worker on a long `delay`, and raise it rather than lower it when in doubt. `edg_target_stalled` is its metric, worth a separate alert from `edg_target_up` because no reachability check can see this one
- Suggest `--downtime-timeouts=false` when the config uses a tight `request_timeout` and the queries are genuinely slow, since otherwise slowness reports as downtime. Suggest a shorter `--downtime-probe` when the user is chaos-testing failover and wants sub-second recovery figures
- Downtime is per-target: every target in a multi-target run gets its own tracker, prober and metric label

### Results file
- `--results <path>` (env `EDG_RESULTS`) writes the run's final numbers to a file once it ends. Nothing else edg prints survives the run: the TUI redraws, the progress table overwrites itself, Prometheus moves on. Suggest it whenever the user wants to compare runs, attach a result to a PR, or collect benchmarks in CI
- The extension picks the format, and there is no flag to override it: `.json` or `.csv`. Anything else is rejected **before** the run starts, so a typo never costs a run's results. Directories in the path are created
- `.json` carries the run metadata (edg version, config path, `started_at`, `duration`) plus one block per target: `name`, `workers`, `downtime` (`total_seconds`, `longest_seconds`, `outages`, `availability_pct`), `queries`, `transactions` and `totals`
- `.csv` flattens to one row per query, transaction and target total, columns `target,section,name,count,commits,rollbacks,errors,retries,p90_ms,p95_ms,p99_ms,rate`. The `section` column is `query`, `transaction` or `total`. Run metadata is omitted - suggest `.json` when it matters, `.csv` when the user is plotting
- `workers` is the **peak**, since a staged run passes through several counts and ends at none. `rate` is the whole-run average: executions per second for a query, commits per second for a transaction
- Ignored queries are excluded, as everywhere else, and transactions are excluded from `totals` so their queries aren't counted twice
- A multi-target run writes one file either way, every target keyed by the `target` column / its own block

### Prometheus metrics
- `--metrics-addr :9090` (env `EDG_METRICS_ADDR`) starts an HTTP server serving `/metrics` for the life of the run. Works on anything that drives a workload: `run`, `all`, `perf breakpoint`, `workload <name> run`. Nothing is exported without it, so suggest it whenever the user mentions Grafana, dashboards, or watching a long run from somewhere other than the terminal
- Check it with `curl -s localhost:9090/metrics | grep edg_`
- Published: `edg_query_duration_seconds` (histogram, so `_bucket` / `_count` / `_sum`), `edg_query_errors_total`, `edg_query_retries_total`, `edg_transaction_commits_total`, `edg_transaction_rollbacks_total`, `edg_workers` (gauge), plus the four downtime metrics
- Every metric carries `query`, `target` and `region` labels (`edg_workers` has no `query`; `region` is currently always empty outside a cluster run, where each agent sets it with `--region`). A single-database run reports `target="default"`, so one endpoint serves both sides of a comparison and a panel splits them with `by (target)`
- Useful PromQL: QPS is `rate(edg_query_duration_seconds_count[1m])`, p99 is `histogram_quantile(0.99, rate(edg_query_duration_seconds_bucket[1m]))`, average latency is `rate(..._sum[1m]) / rate(..._count[1m])`. Downtime is a gauge whose total can move by more than a scrape interval, so read it with `max_over_time`, never `rate`
- It's a live view, not a record: nothing survives the process. Pair it with `--results` when the numbers need to outlast the run
- `ignore: true` queries are absent here too

### Connection pool and lifetime
- `--pool-size` caps open connections, `--max-conn-lifetime` (default `30m`, `0` = never) caps how long one lives before it's closed and replaced, and `--max-conn-lifetime-jitter` (default `5m`) adds up to that much at random per connection so a pool opened together doesn't recycle together
- Recycling is what exercises reconnect paths and lets a load balancer rebalance, so lower it (a minute or two) when the user is testing failover, a pooler, or a rolling restart - and set it to `0` when a reconnect storm would muddy what they're measuring

### Worker count
- The TUI status bar and the non-TUI progress line both report the workers running *at that instant* (`12s / 5m0s  workers: 16`), not the count a stage declared. They differ during a `ramp_duration` (workers arrive one at a time), between stages, and when a worker stops early on `fail`
- The end-of-run summary reports the peak instead, because every worker has finished by then. Same figure as the `edg_workers` Prometheus gauge and the results file's `workers`
- Each target in a multi-target run reports its own count, on its section heading (`A - alpha  workers: 5`) rather than the shared status bar, since targets parse their own configs and can run different worker counts simultaneously. Same in the side-by-side TUI and the summary

### Think time
- `wait: 200ms` on a query or transaction pauses the worker after it, which is how a config models a user reading the page rather than hammering the database. A capture-generated config sets it from the real inter-arrival times
- `--no-wait` (env `EDG_NO_WAIT`) ignores every `wait` in the config for one run. Use it to turn a realistic workload into a saturation test without touching the file - and remember the latencies then describe a database under a load nobody asked it for
- `wait` is simulated time under a `sim` block, so compression shortens it with everything else

### Request Timeout
- Setting `request_timeout` on a query applies a per-execution timeout
- If the query exceeds the deadline, it's cancelled and counted as an error
- Overrides the `--request-timeout` CLI flag passed to the run command
  ```edg
  run {
    fast_lookup(request_timeout: 500ms)
      `SELECT * FROM users WHERE id = $1`
      (ref('fetch_users').id)
  }
  ```

### Retries
- `retries` on a query or transaction runs it again when it fails, overriding the `--retries` CLI flag for that one
- Object form only: `retries: { max: 10, backoff: 1ms, cap: 500ms, args: reuse, on: [retryable] }`
  - `max` (required) is attempts *after* the first, so `max: 2` runs the statement at most three times
  - `backoff` is the delay before the first retry, doubling after that. Omit it to retry as fast as the database will take the attempts
  - `cap` bounds the doubling and requires `backoff`
  - `args` is `reuse` (default, sends the same arguments again) or `regenerate` (draws fresh ones, costing another value from every sequence and uniqueness pool the query touches)
  - `on` is the classes of error to repeat, defaulting to `[retryable]`. A bare class is accepted too: `on: all`
- By default only errors a retry could clear are repeated: serialization failures, deadlocks, lock timeouts, request timeouts, connection loss. A unique violation or syntax error fails on the first attempt whatever `max` says
- `on` replaces that default with a list, matching if **any** listed class matches, so it both widens and narrows:
  - `retryable` - the default: contention, overload, request timeouts, unreachability
  - `down` - unreachability and timeouts only, a strict subset of `retryable`. Use it to ride out an outage while letting contention surface as errors
  - `constraint` - rows the database refused: unique, foreign key, check, not-null
  - `all` - every error, including ones no retry can clear
- `on: [constraint]` is usually worth pairing with `args: regenerate`, since a collision on a value the arguments supplied needs a different value to clear. Not a rule, though - a foreign key violation clears when a concurrent query commits the parent row, and a unique violation on a server-generated key never involved the arguments. `edg doctor` warns about the pairing on a query that sends arguments, and says nothing when it sends none
- `on: [all]` never needs `args: regenerate`: most of what it catches is contention and connection loss, where resending the same statement is the point
- `on: [all]` alongside any other class is a config error (it already covers everything), as is a duplicated class
- Cancellation is never retried, including under `on: [all]`
- Widening doesn't affect downtime: the availability trackers key off unreachability specifically, so retried constraint violations never read as an outage
- `retries` on a query **inside a transaction** is a config error - the first failing statement has already aborted the transaction. Put it on the transaction instead
- A batch query retries each batch separately
- Retried-and-recovered executions report one success, not a run of errors. The count surfaces as a `RETRIES` column, the `edg_query_retries_total` metric, and the `retry_count`/`retry_rate` expectation metrics
- Downtime is the exception: each failed attempt reaches the availability trackers as it happens, so a workload retrying through an outage still reports itself down instead of going quiet
  ```edg
  run {
    insert_user(retries: { max: 10 })
      `INSERT INTO users (email) VALUES ($1)`
      (gen('email'))

    # A duplicate email can only succeed with a different email.
    signup(retries: { max: 5, on: [retryable, constraint], args: regenerate })
      `INSERT INTO users (email) VALUES ($1)`
      (gen('email'))

    # Ride out an outage without papering over contention.
    read_users(type: query, retries: { max: 20, on: [down], backoff: 10ms, cap: 1s })
      `SELECT * FROM users LIMIT 100`

    transaction transfer(retries: { max: 10, backoff: 1ms, cap: 500ms }) {
      debit  `UPDATE account SET balance = balance - 100 WHERE id = $1` (gen('number:1,1000'))
      credit `UPDATE account SET balance = balance + 100 WHERE id = $1` (gen('number:1,1000'))
    }
  }
  ```

### Formatting
- SQL goes in backticks - no indentation concerns
- Single-line sections are fine: `deseed { truncate_users \`TRUNCATE TABLE users CASCADE\` }`
- Use `#` for comments
- Name every query descriptively
- `edg fmt file.edg` rewrites a config in canonical form (reads stdin with no arguments), so hand-written spacing doesn't need fussing over. Mention the `edg-lang` VS Code extension to anyone editing configs by hand: it speaks to `edg lsp` for completion, hover docs, go-to-definition and live diagnostics

## Example

```edg
let users = 10000
let orders = 50000
let batch_size = 1000

up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT now()
  )`

  create_orders `CREATE TABLE IF NOT EXISTS orders (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    total DECIMAL(10,2) NOT NULL,
    status VARCHAR(20) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT now()
  )`
}

seed {
  seed_users(count: users, size: batch_size)
    `INSERT INTO users (id, email, name) __values__`
    (uuid_v7(), gen('email'), gen('firstname') + ' ' + gen('lastname'))

  seed_orders(count: orders, size: batch_size)
    `INSERT INTO orders (id, user_id, total, status) __values__`
    (
      uuid_v7(),
      ref('fetch_users').id,
      uniform.float(5.00, 500.00, 2),
      set(['pending', 'shipped', 'delivered', 'cancelled'], [40, 30, 25, 5])
    )
}

init {
  fetch_users `SELECT id, email FROM users`
}

run {
  get_user_orders
    `SELECT id, total, status, created_at
     FROM orders
     WHERE user_id = $1
     ORDER BY created_at DESC
     LIMIT 10`
    (ref('fetch_users').id)

  place_order
    `INSERT INTO orders (id, user_id, total, status)
     VALUES ($1, $2, $3, 'pending')`
    (uuid_v7(), ref('fetch_users').id, uniform.float(5.00, 500.00, 2))
}

weights {
  get_user_orders = 70
  place_order = 30
}

deseed {
  truncate_orders `TRUNCATE TABLE orders`
  truncate_users `TRUNCATE TABLE users`
}

down {
  drop_orders `DROP TABLE IF EXISTS orders`
  drop_users `DROP TABLE IF EXISTS users`
}
```

## Database-Specific Patterns

Apply these patterns based on the target driver.

### pgx (PostgreSQL / CockroachDB)

- **UUIDs**: Native `UUID` type with `DEFAULT gen_random_uuid()`
- **Strings**: Use `STRING` (CockroachDB) or `VARCHAR(n)` (PostgreSQL)
- **Bind params**: pgx and dsql are the only drivers that receive `$N` as real bind params rather than inlined literals, which lets it cache prepared statements per connection. This only applies when every arg in the set is bindable - a float, slice, map or raw SQL arg makes edg inline the whole set, and pgx then uses the simple protocol, re-planning the statement on every execution. For hot `run` queries prefer integer and string args (wrap float generators in `int()`) over `uniform.float`
- **Timestamps**: `DEFAULT now()`
- **Row generation in seed**: Use `generate_series(1, $1)` for bulk generation inside SQL
- **Array columns**: Use `ARRAY[...]` type and `array(minN, maxN, pattern)` expression
- **Vector columns**: Use `VECTOR(n)` type and `vector(dims, clusters, spread)` expression for synthetic clustered vectors, or `embed(text...)` for real embeddings from an external API. `embed()` requires `--embed-api-key`; dimensions must match the `VECTOR(n)` column type and `--embed-dimensions` flag. Use `--embed-max-batch` to limit texts per API call in batch queries
- **Batch expansion (unnest)**: Use `unnest(string_to_array('$1', __sep__))` to expand batch args into rows. `__sep__` is a query-text token that emits the correct SQL separator function for the target driver (`chr(31)` for pgx, `CHAR(31)` for MySQL/MSSQL, `codepoints-to-string(31)` for Oracle, `CODE_POINTS_TO_STRING([31])` for Spanner)
- **Batch expansion (__values__)**: Use `__values__` to generate a multi-row VALUES clause. Simpler than unnest and produces one INSERT per batch:
  ```sql
  INSERT INTO t (name, email) __values__
  ```
- **Batch upsert (__values__)**: Combine `__values__` with `ON CONFLICT`:
  ```sql
  INSERT INTO t (name, price) __values__
  ON CONFLICT (name) DO UPDATE SET price = EXCLUDED.price
  ```
- **Batch update (__values__)**: Use a CTE with `__values__`:
  ```sql
  UPDATE t SET price = v.price
  FROM (__values__) AS v(id, price)
  WHERE t.id = v.id::UUID
  ```
- **Upsert**: `ON CONFLICT (col) DO UPDATE SET ...`
- **Pagination**: `LIMIT $1 OFFSET $2`
- **Random ordering**: `ORDER BY random()`
- **Cleanup**: `TRUNCATE TABLE ... CASCADE`
- **DDL safety**: `CREATE TABLE IF NOT EXISTS`, `DROP TABLE IF EXISTS`

### mysql

- **UUIDs**: Use `CHAR(36)` with `DEFAULT (UUID())`
- **Strings**: `VARCHAR(n)` - always specify length
- **Timestamps**: `DEFAULT CURRENT_TIMESTAMP`
- **Row generation in seed**: Use a recursive CTE:
  ```sql
  WITH RECURSIVE seq AS (
    SELECT 1 AS s UNION ALL SELECT s + 1 FROM seq WHERE s < $1
  ) SELECT * FROM seq
  ```
- **Batch expansion (JSON_TABLE)**: Use `JSON_TABLE` to convert batch args into rows. `__sep__` emits the driver-aware separator:
  ```sql
  SELECT j.val FROM JSON_TABLE(
    CONCAT('["', REPLACE('$1', __sep__, '","'), '"]'),
    '$[*]' COLUMNS(val VARCHAR(255) PATH '$')
  ) j
  ```
- **Batch expansion (__values__)**: Use `__values__` for simpler multi-row VALUES:
  ```sql
  INSERT INTO t (name, email) __values__
  ```
- **Upsert**: `ON DUPLICATE KEY UPDATE col = VALUES(col)`
- **Categorical selection**: Use `ELT(index, 'val1', 'val2', ...)` instead of array indexing
- **Random ordering**: `ORDER BY RAND()`
- **Cleanup**: `DELETE FROM table` (preferred over TRUNCATE for FK-safe cleanup)

### mssql (SQL Server)

- **UUIDs**: `UNIQUEIDENTIFIER` with `DEFAULT NEWID()`
- **Strings**: `NVARCHAR(n)` for Unicode support, `NVARCHAR(MAX)` for unlimited
- **Timestamps**: `DATETIME2` with `DEFAULT GETDATE()`
- **Row generation in seed**: Recursive CTE with `OPTION (MAXRECURSION 0)`:
  ```sql
  WITH seq AS (
    SELECT 1 AS s UNION ALL SELECT s + 1 FROM seq WHERE s < $1
  ) SELECT * FROM seq OPTION (MAXRECURSION 0)
  ```
- **Batch expansion (OPENJSON)**: Use `batch_format: json` and `OPENJSON`:
  ```sql
  SELECT value FROM OPENJSON('$1')
  ```
- **Batch expansion (__values__)**: Use `__values__` for simpler multi-row VALUES (max 1000 rows per INSERT):
  ```sql
  INSERT INTO t (name, email) __values__
  ```
- **Upsert**: Use `MERGE INTO ... USING ... ON ... WHEN MATCHED THEN UPDATE ... WHEN NOT MATCHED THEN INSERT ...`
- **DDL safety**: Wrap in existence check:
  ```sql
  IF OBJECT_ID('table_name', 'U') IS NULL CREATE TABLE table_name (...)
  ```
- **Pagination**: `OFFSET @p1 ROWS FETCH NEXT @p2 ROWS ONLY`
- **Random ordering**: `ORDER BY NEWID()`
- **Cleanup**: `DELETE FROM table` (preferred)

### oracle

- **Identifiers**: `NUMBER GENERATED ALWAYS AS IDENTITY` for auto-increment, or explicit `NUMBER` type (UUID is uncommon)
- **Strings**: `VARCHAR2(n)` - Oracle-specific type
- **Timestamps**: `DEFAULT SYSTIMESTAMP`
- **Row generation in seed**: Use `CONNECT BY`:
  ```sql
  SELECT LEVEL FROM DUAL CONNECT BY LEVEL <= $1
  ```
- **Batch expansion (XMLTABLE)**: Use `XMLTABLE` to expand batch args. `__sep__` emits the driver-aware separator:
  ```sql
  SELECT column_value FROM XMLTABLE(('"' || REPLACE('$1', __sep__, '","') || '"'))
  ```
- **Batch expansion (__values__)**: Use `__values__(table(col1, col2))` for Oracle `INSERT ALL`:
  ```sql
  INSERT ALL __values__(product(name, price))
  ```
  Generates: `INTO product (name, price) VALUES (...)\nINTO product ... \nSELECT 1 FROM DUAL`
- **Upsert**: Use `MERGE INTO ... USING (SELECT :1 AS col FROM DUAL) src ON ... WHEN MATCHED THEN UPDATE ... WHEN NOT MATCHED THEN INSERT ...`
- **DDL safety**: Wrap in PL/SQL with exception handling:
  ```sql
  BEGIN
    EXECUTE IMMEDIATE 'CREATE TABLE ...';
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE != -955 THEN RAISE; END IF;
  END;
  ```
- **Drop safety**: `DROP TABLE ... CASCADE CONSTRAINTS PURGE`
- **Categorical selection**: Use `DECODE(index, 1, 'val1', 2, 'val2', ...)` instead of array indexing
- **Random functions**: `DBMS_RANDOM.VALUE()` for floats, `DBMS_RANDOM.STRING()` for strings
- **Pagination**: `FETCH FIRST :1 ROWS ONLY`
- **Random ordering**: `ORDER BY DBMS_RANDOM.VALUE`

### spanner (Google Cloud Spanner)

- **Types**: `INT64`, `FLOAT64`, `NUMERIC`, `STRING(n)`, `BOOL`, `TIMESTAMP`, `BYTES(n)`
- **UUIDs**: Use `STRING(36)` with `DEFAULT (GENERATE_UUID())`
- **Strings**: `STRING(n)` - always specify max length
- **Timestamps**: `TIMESTAMP` with `DEFAULT (CURRENT_TIMESTAMP())`
- **No `RAND()`**: Use `MOD(ABS(FARM_FINGERPRINT(GENERATE_UUID())), N)` for random integers
- **No `CHR()`**: Use `CODE_POINTS_TO_STRING([code_point])` instead
- **No `TRUNCATE`**: Use `DELETE FROM table WHERE TRUE` for deseed
- **No `UNNEST(...) AS v(col1, col2)`**: Column aliasing on UNNEST is unsupported. Use `__values__` instead
- **Drop indexes before tables**: Spanner requires `DROP INDEX IF EXISTS idx` before `DROP TABLE IF EXISTS t` in the `down` section
- **Strict typing with bind params**: Spanner rejects a float bound to an INT64 column over native bind params (`@pN`), so wrap a genuinely float-valued generator in `int()`: `int(uniform.float(1, 100, 2))`. `gen('number:1,100')` needs no wrapping - `gen()` parses its output to `int64` before anything else, so it already arrives as an integer
- **String bind params**: If a ref value needs STRING type for Spanner bind params, use `template('%v', value)` or inlined `'$1'` placeholders instead of `@pN`
- **Batch expansion**: Use `__values__` (recommended) or `UNNEST(SPLIT('$1', CODE_POINTS_TO_STRING([31]))) AS val`
- **Random ordering**: `TABLESAMPLE RESERVOIR (N ROWS)` or `ORDER BY FARM_FINGERPRINT(GENERATE_UUID())`
- **Upsert**: `INSERT OR UPDATE INTO t (...) VALUES (...)`
- **Ignore duplicates**: `INSERT OR IGNORE INTO t (...) VALUES (...)`
- **Pagination**: `LIMIT @p1 OFFSET @p2`
- **DDL safety**: `CREATE TABLE IF NOT EXISTS`, `DROP TABLE IF EXISTS`

### dsql (Aurora DSQL)

- Follows the same patterns as `pgx` (uses PostgreSQL wire protocol)
- Note: Some CockroachDB-specific SQL (e.g., `STRING` type) may not be available; prefer standard PostgreSQL types

### mongodb

MongoDB uses BSON/JSON command syntax instead of SQL. Queries are JSON objects specifying the command and its parameters.

- **Collections (not tables)**: Use `{"create": "name"}` to create, `{"drop": "name"}` to drop
- **Inserts**: `{"insert": "collection", "documents": [{"_id": $1, "field": $2}]}`
- **Reads**: `{"find": "collection", "filter": {}}` or `{"find": "collection", "filter": {"field": $1}}`
- **Deletes**: `{"delete": "collection", "deletes": [{"q": {}, "limit": 0}]}`
- **Updates**: `{"update": "collection", "updates": [{"q": {"_id": $1}, "u": {"$set": {"field": $2}}}]}`
- **Placeholders**: `$1`, `$2`, etc. are inlined directly into the JSON command text
- **No DDL types**: MongoDB is schemaless; `up` creates collections, `down` drops them
- **Batch inserts**: Use `exec_batch` with `count`/`size`; each batch inserts one document per execution
- **Reference data**: Use `{"find": "collection", "filter": {}}` in `seed` or `init` with `type: query` to populate datasets
- **ObjectIDs**: Use `objectid()` to generate MongoDB ObjectIDs. Format as `{"$oid": "$1"}` in JSON commands
- **Transactions**: edg supports `transaction` blocks for MongoDB using multi-document sessions. Commands run within a session context and are committed or rolled back atomically. Use the same `transaction` / `let` / `rollback_if` syntax as SQL drivers
- **Transaction-safe counting**: The `count` command and `$count` aggregation stage can't be used inside multi-document transactions. Use `$group` with `$cond` instead - it always returns a document even when no rows match:
  ```json
  {"aggregate": "coll", "pipeline": [{"$group": {"_id": null, "n": {"$sum": {"$cond": [{"$eq": ["$field", true]}, 1, 0]}}}}], "cursor": {}}
  ```
- **Consistency tuning**: MongoDB tuning is done via URI parameters in `--url`, not dedicated CLI flags. Append `?w=majority` for write concern, `?readConcernLevel=majority` for read concern, and `?readPreference=secondaryPreferred` for read routing. Use `--retries 3` to handle transient `WriteConflict` errors under contention

Example:
```edg
up {
  create_users `{"create": "users"}`
}

seed {
  insert_users(count: 1000)
    `{"insert": "users", "documents": [{"_id": $1, "email": $2}]}`
    (gen('uuid'), gen('email'))

  fetch_users `{"find": "users", "filter": {}}`
}

init {
  load_users `{"find": "users", "filter": {}}`
}

run {
  get_user `{"find": "users", "filter": {"_id": $1}}`
    (ref('load_users')._id)
}

deseed {
  delete_users `{"delete": "users", "deletes": [{"q": {}, "limit": 0}]}`
}

down {
  drop_users `{"drop": "users"}`
}
```

### cassandra

Cassandra uses CQL (Cassandra Query Language). Tables must live inside a keyspace.

- **Keyspaces**: `CREATE KEYSPACE IF NOT EXISTS ks WITH replication = {'class': 'SimpleStrategy', 'replication_factor': 1}`
- **Tables**: `CREATE TABLE IF NOT EXISTS ks.table (id UUID PRIMARY KEY, ...)`
- **Column types**: `UUID`, `TEXT`, `INT`, `DOUBLE`, `TIMESTAMP`, `BOOLEAN`, `BLOB`
- **No `DEFAULT` values**: Generate all values in args (e.g., `gen('uuid')` for UUIDs)
- **Inserts**: Standard `INSERT INTO ks.table (col1, col2) VALUES ($1, $2)`
- **Reads**: `SELECT col1, col2 FROM ks.table` or `SELECT ... WHERE partition_key = $1`
- **Batch inserts**: Use `exec_batch` with `count`/`size`; edg uses Cassandra's unlogged batch internally
- **Cleanup**: `TRUNCATE ks.table` for deseed
- **Teardown**: `DROP TABLE IF EXISTS ks.table` then `DROP KEYSPACE IF EXISTS ks`
- **Placeholders**: Use `$1`, `$2`, etc.; edg converts to `?` automatically
- **Transactions**: edg supports `transaction` blocks for Cassandra using logged batches. Reads execute immediately; writes are buffered and committed atomically. Use the same `transaction` / `let` / `rollback_if` syntax as SQL drivers
- **Multi-host URLs**: Comma-separated hosts in the URL: `cassandra://user:pass@host1,host2,host3:9042/keyspace`. Port and auth apply to all hosts
- **Consistency tuning**: Use `--cassandra-default-consistency` to set read/write consistency (`one`, `quorum`, `all`, `local_quorum`, etc.). Default is `quorum`
- **Serial consistency**: Use `--cassandra-serial-consistency` for lightweight transactions (LWT). Values: `serial` (global Paxos) or `local_serial` (local DC only, default)
- **Idempotent queries**: Use `--cassandra-idempotent` to enable speculative execution and retry on other nodes. Safe for reads and repeatable writes
- **No discovery**: Use `--cassandra-no-discovery` to skip `system.peers` lookup and connect only to seed hosts. Useful behind load balancers or for faster startup
- **LWT workloads**: Require `--no-atomic-tx` since Cassandra doesn't support `IF` conditions inside batches

Example:
```edg
up {
  create_keyspace `CREATE KEYSPACE IF NOT EXISTS edg
    WITH replication = {'class': 'SimpleStrategy', 'replication_factor': 1}`

  create_users `CREATE TABLE IF NOT EXISTS edg.users (
    id UUID PRIMARY KEY,
    email TEXT
  )`
}

seed {
  insert_users(count: 1000)
    `INSERT INTO edg.users (id, email) VALUES ($1, $2)`
    (gen('uuid'), gen('email'))

  fetch_users `SELECT id, email FROM edg.users`
}

init {
  load_users `SELECT id FROM edg.users`
}

run {
  get_user `SELECT id, email FROM edg.users WHERE id = $1`
    (ref('load_users').id)
}

deseed { truncate_users `TRUNCATE edg.users` }

down {
  drop_users `DROP TABLE IF EXISTS edg.users`
  drop_keyspace `DROP KEYSPACE IF EXISTS edg`
}
```

### sqlite

SQLite is embedded, so the `--url` is a file path or `file:` URI rather than a host. edg passes it to the driver unchanged.

- **Placeholders**: `?` (positional). Note `?` can't be repeated; if a value is needed twice, add it twice to the args
- **Batch inserts**: `__columns__`/`__values__` work as they do on Postgres
- **No `TRUNCATE`**: use `DELETE FROM t` for deseed
- **No inline indexes**: `CREATE INDEX IF NOT EXISTS idx ON t (col)` as its own `up` query
- **Type affinity**: `TEXT` for UUIDs, `INTEGER`, `REAL`, `BLOB`, `TIMESTAMP`. Any type name is accepted; affinity is derived from it
- **Single writer**: SQLite serialises writers. Multi-worker write workloads need `?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_txlock=immediate` in the URL, or they fail with `database is locked (5) (SQLITE_BUSY)`. `_txlock=immediate` matters for any transaction that reads before it writes: a deferred transaction fails its lock upgrade with `database is locked (517)`, which `busy_timeout` doesn't retry. `--pool-size 1` also works, at the cost of concurrency
- **`:memory:`**: each connection gets its own private database, so pair it with `--pool-size 1`
- **Function equivalents**: `UUID()` -> `lower(hex(randomblob(16)))`, `RAND()` -> `abs(random()) % 1000000 / 1000000.0`, `FLOOR(RAND()*N)` -> `abs(random()) % N`, `MD5(RAND())` -> `hex(randomblob(16))`, `CONCAT(a,b)` -> `a || b`, `SUBSTRING` -> `substr`, `IF(c,a,b)` -> `iif(c,a,b)`, `ELT` -> `CASE`, `NOW()` -> `datetime('now')`, `MOD(a,b)` -> `a % b`, `DATE_ADD(d, INTERVAL n DAY)` -> `date(d, '+n days')`, `ORDER BY RAND()` -> `ORDER BY random()`, `CAST(x AS SIGNED)` -> `CAST(x AS INTEGER)`
- **Upsert**: `INSERT ... ON CONFLICT(col) DO UPDATE SET x = excluded.x`; `INSERT OR IGNORE` to skip duplicates
- **Integer division**: `/` truncates on integers. Divide by `100.0` rather than `100` when a fraction is wanted
- **No `FOR UPDATE`**: writers already serialise, so drop it

Example:
```edg
up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL
  )`

  create_users_email_idx `CREATE INDEX IF NOT EXISTS idx_users_email ON users (email)`
}

seed {
  insert_users(type: exec_batch, count: 1000, size: 100)
    `INSERT INTO users (id, email) __values__` (gen('uuid'), gen('email'))
}

init {
  load_users `SELECT id FROM users`
}

run {
  get_user `SELECT id, email FROM users WHERE id = ?` (ref('load_users').id)
}

deseed { clean_users `DELETE FROM users` }

down { drop_users `DROP TABLE IF EXISTS users` }
```

### libsql

libSQL (Turso) is a SQLite fork with a server in front of it. Everything in the `sqlite` section above applies to the SQL - write the config as if the target were SQLite - and only the connection and the concurrency behaviour differ.

- **URL**: `libsql://db-org.turso.io?authToken=TOKEN` for Turso, or `http://127.0.0.1:8080` / `ws://...` for a self-hosted sqld. `https://`, `http://`, `wss://` and `ws://` all work. The driver rejects unknown query parameters, so the SQLite `_pragma=` settings must not be passed
- **No busy tuning**: the server queues concurrent writers instead of refusing them, so a multi-worker write workload needs none of SQLite's WAL/`busy_timeout`/`_txlock` settings and never sees `SQLITE_BUSY`. Write contention shows up as latency
- **Every statement is a round trip**: there is no local file, so throughput against a remote Turso database measures the network as well as the database
- **Database name**: `main`, as in SQLite, for `edg init --database`
- **Local files**: a `file:` URL works but just opens the embedded engine - use `--driver sqlite` for that

The config is identical to the `sqlite` example above; only `--driver libsql --url "libsql://..."` changes.

### redis

Redis queries are commands, written as you'd type them into `redis-cli`. There is no schema and no SQL.

- **Placeholders**: `$1`, `$2`, ... inlined into the command text, so the same placeholder can be repeated
- **Quoting**: arguments containing spaces can be wrapped in `"` or `'`; quotes are stripped
- **Type inference**: no Redis command matches edg's verb inference, so commands default to `query`. Mark writes `type: exec` to skip reading a reply
- **Replies as rows**: a hash is one row of fields, an array is one row per element under a `value` column, a scalar is a single `value`. A missing key yields no rows rather than an error
- **`up`**: `PING` - there is no DDL, but it keeps the lifecycle uniform
- **Reads for `init`**: no `SELECT`, so use a cursored `SCAN` wrapped in `EVAL`. Never `KEYS`, which blocks the server for the whole sweep. Refer to the results as `ref('fetch_x').value`
- **Cleanup**: `SCAN` + `UNLINK` in a Lua script for deseed/down. `UNLINK` frees keys on a background thread; `DEL` blocks
- **Batches**: `exec_batch` sends commands in a single non-transactional pipeline, applied independently
- **Transactions**: `transaction` blocks use `MULTI`/`EXEC`. Writes queue until commit, reads run immediately, so a transaction can't read its own uncommitted writes. `rollback_if` issues `DISCARD`, which can't undo reads that already ran
- **No prepared statements**: `prepared: true` errors with `driver does not support prepared statements`
- **Numbers**: `uniform.int` returns an integer; `uniform.float` returns a float. Wrap the float form in `int()` where Redis requires an integer (`HINCRBY`, `EXPIRE`, `SETRANGE`)
- **URLs**: `redis://user:pass@host:6379/0`. A bare `host:port` is accepted and prefixed automatically
- **Built-in workloads**: only `kv` and `ycsb` ship a Redis config

Example:
```edg
up {
  create(type: exec) `PING`
}

seed {
  insert_users(type: exec_batch, count: 1000, size: 100)
    `HSET user:$1 email $2 visits $3` (seq(1, 1), gen('email'), int(uniform.int(1, 100)))
}

init {
  load_users(type: query)
    `EVAL "local c=0 local out={} repeat local r=redis.call('SCAN',c,'MATCH',ARGV[1],'COUNT',1000) c=tonumber(r[1]) for _,k in ipairs(r[2]) do out[#out+1]=k end until c==0 return out" 0 user:*`
}

run {
  get_user(type: query) `HGETALL ${ref('load_users').value}`

  bump_visits(type: exec) `HINCRBY user:$1 visits 1` (int(uniform.int(1, 1000)))
}

deseed {
  delete_users(type: exec)
    `EVAL "local c=0 repeat local r=redis.call('SCAN',c,'MATCH',ARGV[1],'COUNT',1000) c=tonumber(r[1]) for _,k in ipairs(r[2]) do redis.call('UNLINK',k) end until c==0 return 1" 0 user:*`
}
```

### test

The `test` driver is a set of named in-memory key/value maps, for running a config end to end with no database installed. Commands are plain text, like Redis, but the vocabulary is six commands and nothing else.

- **No URL**: `--driver test` needs no `--url`, and ignores one if given. A `target` must pass `url: ''` and `driver: 'test'` explicitly
- **Process-scoped state**: the store lives for the life of the process, so only `edg all` and `edg run` see seeded data in a later section. Separate `edg up` / `edg seed` invocations each start empty
- **Commands**: `CREATE <map>`, `DROP <map>`, `SET <map> <key> <value>...`, `GET <map> <key>`, `DEL <map> <key>`, `DEL <map> <prefix>*`, `LIST <map> [<prefix>*]`. Anything else errors
- **Maps must exist**: reading or writing a map that was never `CREATE`d is an error, so every config needs an `up` section. `CREATE` is idempotent and keeps existing data
- **`DEL` empties, `DROP` removes**: `DEL m *` clears a map but leaves it usable (what `deseed` wants); `DROP m` removes it (what `down` wants). The trailing `*` is the only wildcard - without it `DEL` matches one key exactly
- **Placeholders**: `$1`, `$2`, ... inlined into the command text
- **Tables are maps**: there is no schema. Each table becomes a map of the same name
- **Flat values**: no record type. A multi-column row is space-joined into one value, so `GET` returns the whole row, not its fields. Column boundaries aren't recoverable
- **Never quote a batch group**: write `SET m $1 $2 $3`, not `SET m $1 "$2 $3"`. Batch expansion skips anything inside quotes, so the quoted form silently writes every row the same separator-laden value instead of erroring
- **Type inference**: as with Redis, mark writes `type: exec` to skip reading a reply
- **Replies as rows**: `GET` is a single `value`; `LIST` is one row per key under `value`, sorted, with bare keys. A missing key yields no rows rather than an error; a missing map is an error
- **Reads for `init`**: `LIST <map>`, then `GET <map> ${ref('fetch_x').value}`
- **Batches**: `exec_batch` splits on the batch separator and applies one write per row
- **Transactions**: writes apply immediately and are reversed from an undo log on rollback, so a transaction *does* read its own uncommitted writes and `rollback_if` behaves as written. Transactions are serialised against each other
- **No prepared statements**: `prepared: true` errors with `driver does not support prepared statements`
- **Not a benchmark**: throughput against an in-memory map is meaningless, and transactions serialise. Use it to check that a config runs
- **Built-in workloads**: only `kv` ships a test config

Example:
```edg
up {
  create(type: exec) `CREATE user`
}

seed {
  insert_users(type: exec_batch, count: 1000, size: 100)
    `SET user $1 $2` (seq(1, 1), gen('email'))
}

init {
  load_users(type: query) `LIST user`
}

run {
  get_user(type: query) `GET user ${ref('load_users').value}`

  set_user(type: exec) `SET user $1 $2` (int(uniform.int(1, 1000)), gen('email'))
}

deseed {
  delete_users(type: exec) `DEL user *`
}

down {
  drop_users(type: exec) `DROP user`
}
```

## Built-in workloads

Sixteen benchmarks ship inside the binary, so a user asking for a standard one needs a command, not a config. Don't hand-write TPC-C.

```sh
edg workload tpcc all --driver pgx --url "$URL" -w 50 -d 10m
```

| Workload | What it is |
|---|---|
| `bank` | Account transfers - contention and correctness |
| `ch-benchmark` | CH-benCHmark: TPC-C transactions alongside TPC-H analytics |
| `consistency` | Concurrency anomaly stress test (dirty reads, phantoms, write skew, lost updates) |
| `kv` | Key-value reads and writes |
| `movr` | Vehicle sharing - rides, vehicles, users |
| `seats` | Airline reservations, booking contention |
| `sysbench-insert` / `sysbench-point-select` / `sysbench-read-write` / `sysbench-update-index` | The four sysbench OLTP micro-benchmarks |
| `tatp` | Telecom TAP: 80% reads, 20% writes |
| `tpcc` | Full TPC-C, all five transaction profiles |
| `tpch` | TPC-H decision support |
| `ttlbench` | Insert throughput under row-level TTL pressure |
| `ttllogger` | Log ingestion with TTL expiry |
| `ycsb` | YCSB, configurable profiles |

- Each takes the whole lifecycle - `up`, `seed`, `run`, `deseed`, `reseed`, `down`, `all` - and picks the config matching `--driver` by itself. `--config` isn't needed and is ignored
- Not every workload models every driver. A missing pair fails up front with `workload "tpcc" has no config for driver "redis"` rather than half-creating a schema. Redis only has `kv` and `ycsb`
- Every normal flag works: `-w`, `-d`, `--rng-seed`, `--tui`, `--metrics-addr`, `--results`, the `--max-*` safety caps. `consistency` also takes `--no-atomic-tx`, which is the point of it - run it both ways and compare what anomalies appear
- To customise one, copy the matching `.edg` out of the edg repo (`pkg/workload/<name>/<driver>.edg`) and edit it as a normal config. There's no flag that dumps it
- SQLite allows one writer at a time, so a write-heavy workload on more than one worker needs WAL and a busy timeout in the URL: `file:tpcc.db?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_txlock=immediate`

## Generating from an existing database

If the user already has a database with tables, suggest `edg init` to generate a starting config:

```sh
# PostgreSQL / CockroachDB
edg init --driver pgx --url "postgres://..." --schema public > workload.edg

# MySQL (use --database for the database name)
edg init --driver mysql --url "root:pass@tcp(localhost:3306)/dbname?parseTime=true" --database dbname > workload.edg

# MSSQL
edg init --driver mssql --url "sqlserver://..." --schema dbo > workload.edg

# Oracle
edg init --driver oracle --url "oracle://..." --schema SYSTEM > workload.edg

# Aurora DSQL
edg init --driver dsql --url "clusterid.dsql.us-east-1.on.aws" --schema public > workload.edg

# SQLite (the attached schema is "main" unless the caller has ATTACHed others)
edg init --driver sqlite --url "file:edg.db" --database main > workload.edg
```

The `--schema` and `--database` flags are interchangeable. Use `--schema` for drivers where the value is a schema name (pgx, dsql, mssql, oracle) and `--database` for drivers where it's a database name (mysql, sqlite, libsql).

Redis has no schema to inspect, so `edg init` doesn't support it. Use `edg scaffold` instead, which generates a config from a table/column description rather than a live database.

The generated config is a starting point, seed expressions will match column types and constraints but won't produce realistic data. The user should refine the config after generation.

## Capturing from real query statistics

If the user wants to generate a workload config that approximates a real production workload, suggest `edg capture`. It reads query statistics from built-in stats views (`pg_stat_statements` for PostgreSQL, `crdb_internal.statement_statistics` for CockroachDB, `performance_schema.events_statements_summary_by_digest` for MySQL) and produces a config with `run`, `weights`, and `stages` sections.

```sh
# CockroachDB
edg capture \
  --driver pgx \
  --flavour cockroachdb \
  --url "postgres://root@localhost:26257/movr?sslmode=disable" \
  --name workload

# PostgreSQL (requires pg_stat_statements extension)
edg capture \
  --driver pgx \
  --flavour postgres \
  --url "postgres://user:pass@localhost:5432/mydb?sslmode=disable" \
  --name workload
```

The `--name` flag is required and specifies the output file name without extension. Capture writes `<name>.edg`.

### Capture flags

| Flag | Required | Default | Description |
|---|---|---|---|
| `--flavour` | Yes | | Database flavour: `postgres`, `cockroachdb`, or `mysql` |
| `--name` | Yes | | Output file name without extension (writes `.edg`) |
| `--min-calls` | No | `10` | Minimum call count to include a query |
| `--top` | No | `50` | Maximum number of queries to include |
| `--duration` | No | `1h` | Assumed observation window for think time calculation |
| `--workers` | No | `10` | Number of workers in the generated config |
| `--schema` | No | | Schema or database name to introspect for `up`/`down` DDL |
| `--database` | No | | Alias for `--schema` |

### Schema introspection with capture

When `--schema` or `--database` is provided, capture also inspects the target schema and adds `up` (CREATE TABLE) and `down` (DROP TABLE IF EXISTS) sections to the output. This uses the same introspection logic as `edg init`, reading the database's own DDL and sorting tables by foreign key dependencies. This produces a self-contained config that can create the schema, run the workload, and tear it down.

```sh
edg capture \
  --driver pgx \
  --flavour cockroachdb \
  --url "postgres://root@localhost:26257/movr?sslmode=disable" \
  --schema public \
  --name workload
```

Without `--schema`, the output contains only `stages`, `weights`, and `run` - suitable for replaying against an existing database.

### Captured config notes

- Query parameters are set to `TODO` placeholders. The user must replace these with appropriate expressions (e.g., `ref('fetch_users').id`).
- `weights` are proportional to observed call counts.
- Per-query `wait` durations are derived from inter-arrival times.
- A single `stages` entry is generated matching the observation window and worker count.

## Common Mistakes

Don't generate configs with these errors:

| Mistake | Why it breaks | Fix |
|---|---|---|
| SELECT in `init` without explicit type | Type inferred as `exec` from context, won't populate named dataset | Ensure init SELECT queries populate datasets correctly |
| `ref('x')` before dataset `x` is populated | No `init` or `seed` query named `x` exists | Add an `init` or `seed` query that populates `x` |
| Batch types inside `transaction` | Not supported - batch types can't be used in transactions | Use regular queries inside transactions |
| `prepared: true` inside `transaction` | Not supported | Remove `prepared: true` from transaction queries |
| `prepared: true` on a query taking a float arg | Prepared binds the float; inlining rounds it. `uniform.float(0.0, 1000.0, 2)` returning `855.73` stores `856` inlined but `855` prepared | Wrap in `int()` if you want the prepared path, or drop `prepared: true` |
| A write whose leading verb edg can't classify, left untyped in a drain loop | Falls back to `query`, so `affected()` counts rows returned - zero for a write - and `until` holds on the first pass | Set `type: exec` on `WITH ...`/`MERGE`/`BEGIN`/`IF ...` statements |
| Mixing named and positional args in one query | Mutually exclusive - use map-style OR list-style, not both | Pick one form per query |
| `seq_global("name")` without a `seq` declaration | Sequence doesn't exist at runtime | Add a top-level `seq name(start: 1, step: 1)` declaration |
| `count`/`size` on non-batch query types | Only valid for batch operations | Add batch count/size as query options |
| `__values__` with MongoDB, Cassandra, or Redis | Only works with SQL drivers (pgx, mysql, mssql, oracle, spanner, sqlite, libsql, dsql) | Use single-document inserts for MongoDB, standard CQL for Cassandra, one command per row for Redis |
| `weights` referencing nonexistent run item | Key must match a query name in `run` section | Fix name or add matching run query |
| `rollback` outside a transaction | `rollback` only valid inside transactions | Use `noop` or remove the entry |
| Standalone `if`/`match` with `weights` | Conditional blocks can't be weighted | Remove conditionals from weighted run or remove `weights` |
| Missing backticks around SQL | Parser expects backtick-delimited SQL | Wrap SQL in backticks |
| Args `(...)` on a new line after SQL backtick | Parser expects identifier, sees `(` - treats args as a new (invalid) query | Put opening `(` on the same line as the closing backtick: `` \`SQL\` ( `` then args can wrap to next lines |

## Staging (file output without a database)

The `edg stage` command generates data to files instead of executing against a database. No `--url` or database connection is required. This is useful for previewing generated data, loading into external tools, or generating migration scripts.

```sh
edg stage --config <path> --format <format> --output-dir <dir>
```

| Flag | Short | Default | Description |
|---|---|---|---|
| `--format` | `-f` | `sql` | Output format: `sql`, `json`, `csv`, `parquet`, or `stdout` |
| `--output-dir` | `-o` | `.` | Directory for output files (created if it doesn't exist) |

### Output formats

| Format | File naming | Description |
|---|---|---|
| `sql` | `{section}.sql` | Executable SQL statements (DDL + one resolved statement per generated row) |
| `json` | `{section}.json` | Objects keyed by query name (data-generating queries only) |
| `csv` | `{section}_{query}.csv` | CSV with headers per data-generating query |
| `parquet` | `{section}_{query}.parquet` | Apache Parquet per data-generating query (all columns as optional byte arrays) |
| `stdout` | *(none)* | Streams resolved SQL to stdout (no files written, log output suppressed) |

### Key behaviours

- Batch queries (`exec_batch`) are expanded into individual rows. The batch CSV-joining logic is bypassed
- Referential integrity is preserved: generated data from earlier queries is stored in memory for `ref`, `ref_each`, `ref_cursor`, `seq_rand`, etc.
- The `--driver` flag still controls SQL value formatting (quote style, hex literals)
- The `--rng-seed` flag produces deterministic, reproducible output
- Column names come from: named args > INSERT column list > fallback `col_1`, `col_2`, etc.
- DDL/DML without args (CREATE, DROP, DELETE, TRUNCATE) is included in SQL output but skipped in JSON/CSV/Parquet

## Finding the Breakpoint (How Much Load It Takes)

When the user asks how many workers, connections or clients their database can take before it falls over - rather than how it performs at a load they've chosen - that's `edg perf breakpoint`, not a config change. It starts at one worker and adds another every `--ramp-interval` until something gives.

```sh
edg perf breakpoint \
  --driver pgx --config workload.edg --url "$URL" \
  --ramp-interval 10s \
  --threshold 30 \
  --stop-p99 100ms \
  --duration 10m
```

- It reuses an ordinary config, but runs the `run` section **only** - `up`, `seed`, `deseed` and `down` are skipped. Schema and data have to be there already, so `edg all` (or `up` + `seed`) comes first
- After the first interval it captures a baseline at one worker: p99, per-worker QPS, error count. Each interval after that, anything that has moved more than `--threshold` percent (default `50`) logs a warning like `WARN p99 degraded baseline=2ms current=4ms change=100.0%`. Warnings repeat while the degradation lasts and never stop the test
- Only the `--stop-*` flags stop it, and they're absolute, not relative to the baseline: `--stop-p99` (duration), `--stop-qps` (total QPS floor), `--stop-errors` (count). The final line is the answer the user wanted: `INFO breakpoint reached reason="p99 12ms exceeds --stop-p99 10ms" workers=47`
- **Always give it an exit.** With no `--stop-*` and no `--duration` it ramps forever. Set `--duration` as the safety net even when a stop condition is set
- Set `--pool-size` to the connection limit production actually has, or you'll find the breakpoint of an unconstrained pool rather than theirs
- Prefer a longer `--ramp-interval` (the `30s` default, or more) - each worker count needs time to settle before the comparison means anything. Short intervals just make the metrics noisy
- Pairs well with `--tui` to watch it happen and `--metrics-addr` for per-query histograms alongside the ramp
- Not the same question as `expect`: expectations assert a run met a bar you set, breakpoint discovers where the bar is

## Sync Configs (Cross-Database Consistency)

When the user wants to test dual-write consistency, CDC pipelines, or cross-database replication, generate **paired configs** - one per database driver - for use with `edg sync run`.

### Requirements for sync-compatible configs

- **Explicit IDs**: Use `INT PRIMARY KEY` with `seq(1, 1)` instead of auto-generated IDs (`SERIAL`, `AUTO_INCREMENT`, `UUID`). Both databases must produce identical IDs.
- **Matching schemas**: Same table names, column names, and logical types. SQL dialect differs (e.g., `DEFAULT NOW()` vs `DEFAULT CURRENT_TIMESTAMP`).
- **Matching seed args**: Both configs must use identical `args` expressions (same `gen()`, `ref()`, `uniform.int()`, `set()`, etc.). The `--rng-seed` flag + PRNG re-seeding ensures identical values. Fetched datasets (`ref`) are sorted deterministically before use, so different database row orderings won't cause divergence.
- **Use `exec_batch`**: Sync configs should use `type: exec_batch` with `count` and `size` for efficient bulk inserts.
- **Batch SQL**: Use `__values__` for a cross-driver multi-row VALUES clause (works with pgx, mysql, mssql, spanner, dsql, and oracle via `__values__(table(cols))`). Also works with `type: exec` + `gen_batch()`/`batch()`/`ref_each()`.
- **Precision for floats**: When comparing across SQL and NoSQL databases, use `uniform.float(min, max, precision)` to generate floats with fixed decimal places. This avoids false mismatches from floating-point representation differences (e.g. `364.8` vs `364.80`).
- **No `run` section**: Sync configs only need `up`, `seed`, `deseed`, and `down`. The benchmark workload is separate.
- **Shared globals**: Both configs should use the same `let` values (row counts, batch sizes).
- **Cassandra batch size**: Cassandra rejects large batches. Use `size: 50` or similar in the config to keep batches small.

### Example

For a CockroachDB + MySQL sync pair, generate two files:

**crdb.edg:**
```edg
let user_count = 1000
let batch_size = 100

up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id INT PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT NOW()
  )`
}

seed {
  seed_users(count: user_count, size: batch_size)
    `INSERT INTO users (id, email, name) __values__`
    (seq(1, 1), gen('email'), gen('name'))
}
```

**mysql.edg:**
```edg
let user_count = 1000
let batch_size = 100

up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id INT PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
  )`
}

seed {
  seed_users(count: user_count, size: batch_size)
    `INSERT INTO users (id, email, name) __values__`
    (seq(1, 1), gen('email'), gen('name'))
}
```

### Usage

After generating paired configs, show the user how to run them:

```sh
edg sync run \
  --source-driver pgx --source-url "postgres://..." --source-config crdb.edg \
  --target-driver mysql --target-url "root:pass@tcp(...)/?parseTime=true" --target-config mysql.edg \
  --rng-seed 42

edg sync verify \
  --source-driver pgx --source-url "postgres://..." \
  --target-driver mysql --target-url "root:pass@tcp(...)/?parseTime=true" \
  --tables users --order-by id --ignore-columns created_at
```

Add `--verbose` to `sync verify` to print individual row-level mismatches. Without it, only the per-table summary is shown.

`sync verify` also takes `--wait` (default `0`), a delay before it starts reading, which is the answer to a CDC pipeline that hasn't caught up yet - `--wait 5s` beats re-running the command until it passes. `--batch-size` (default `10000`) sets how many rows each side pages at a time; drop it for a wide table or a database that chokes on big scans.

`sync verify` supports all drivers except Redis, which has no ordered scan to page through. For Cassandra, use `127.0.0.1` instead of `localhost` in the URL to avoid IPv6 connection warnings.

For CDC mode (source only, replication handles target), omit `--target-config` from `sync run`.

## Compare Configs (Cross-Database Performance)

When the user wants to benchmark one workload against several databases side-by-side, generate **one config per driver** plus a **manifest** naming them as targets.

### The manifest

```edg
# compare.edg
target postgres(url: env('PG_URL'), driver: 'pgx',   config: 'postgres.edg')
target mysql(   url: env('MY_URL'), driver: 'mysql', config: 'mysql.edg')
```

The manifest declares targets and nothing else. Each `config` is an ordinary config that declares no targets of its own, so it still runs standalone. Add a third target and the comparison widens - nothing else changes.

A manifest may point at another manifest, which is how one run compares several *groups* of workloads. Name the group once and aim it at each database from above; the url and driver flow down to the targets inside it:

```edg
# all.edg
target cockroach(url: env('CRDB_URL'), driver: 'pgx', config: 'group.edg')
target postgres(url: env('POSTGRES_URL'), driver: 'pgx', config: 'group.edg')

# group.edg
target oltp(config: 'oltp.edg')
target olap(config: 'olap.edg')
```

That runs four streams - `cockroach.oltp`, `cockroach.olap`, `postgres.oltp`, `postgres.olap` - and each file in the tree is still a config in its own right. Prefer the flat manifest unless the user really is crossing two dimensions; nesting earns its keep only when the same group runs against several databases.

### Requirements for compare-compatible configs

- **Matching schemas**: Same table names, column names, and logical types. SQL dialect differs per driver.
- **Matching seed args**: Both configs should use identical `args` expressions for deterministic seeding with `--rng-seed`.
- **Include a `run` section**: Unlike sync configs, compare configs must include `run` queries that define the workload to benchmark. Both configs should have the same logical queries adapted for each driver's SQL dialect.
- **Same query names**: Use identical query names in every config so the TUI can show side-by-side comparisons per query.
- **Weight parity**: If using `weights`, use the same weights in both configs so the workload mix is comparable.
- **Use `exec_batch`**: Seed sections should use `type: exec_batch` with `count` and `size` for efficient bulk inserts.
- **Batch SQL**: Use `__values__` for cross-driver multi-row VALUES clauses.

### Example

For a Postgres + MySQL comparison, generate two files:

**postgres.edg:**
```edg
let user_count = 1000
let batch_size = 100

up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id INT PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT NOW()
  )`
}

seed {
  seed_users(count: user_count, size: batch_size)
    `INSERT INTO users (id, email, name) __values__`
    (seq(1, 1), gen('email'), gen('name'))
}

run {
  lookup_user
    `SELECT id, email, name FROM users WHERE id = $1`
    (uniform.int(1, user_count))

  insert_user
    `INSERT INTO users (id, email, name) VALUES ($1, $2, $3)
     ON CONFLICT (id) DO NOTHING`
    (gen('number:100000,999999'), gen('email'), gen('name'))
}

weights {
  lookup_user = 80
  insert_user = 20
}
```

**mysql.edg:**
```edg
let user_count = 1000
let batch_size = 100

up {
  create_users `CREATE TABLE IF NOT EXISTS users (
    id INT PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
  )`
}

seed {
  seed_users(count: user_count, size: batch_size)
    `INSERT INTO users (id, email, name) __values__`
    (seq(1, 1), gen('email'), gen('name'))
}

run {
  lookup_user
    `SELECT id, email, name FROM users WHERE id = $1`
    (uniform.int(1, user_count))

  insert_user
    `INSERT INTO users (id, email, name) VALUES ($1, $2, $3)
     ON DUPLICATE KEY UPDATE email = VALUES(email)`
    (gen('number:100000,999999'), gen('email'), gen('name'))
}

weights {
  lookup_user = 80
  insert_user = 20
}
```

### Usage

After generating the configs and the manifest, show the user how to run them:

```sh
export PG_URL="postgres://root:password@localhost:5432/defaultdb?sslmode=disable"
export MY_URL="root:password@tcp(localhost:3306)/defaultdb?parseTime=true"

edg all --config compare.edg --rng-seed 42 -w 4 -d 30s --tui
```

Or run each phase separately with `edg up`, `edg seed`, `edg run`, `edg deseed`, `edg down` - each drives every target. `--target postgres` narrows any of them to one database. `edg reseed` is `deseed` then `seed` in one invocation, for iterating on seed queries without touching the schema.

Add `--tui` for an interactive side-by-side TUI with merged tables and overlaid latency graphs. Without `--tui`, results print to stdout with delta percentages at the end.

- **Matching stats blocks**: If either config declares a `stats` block, `Tab` reaches a stats view that gives each database its own row, built from its own config and stacked at the full terminal width rather than placed side by side, so a stats table doesn't wrap. Declaring the same stats queries in both configs is what lines the rows up; a database whose config declares none says so in its row. The rows share a page and a focused series, so give the terminal some height before suggesting it.
- **Naming the targets**: each section is headed by its position and the target's name - `A - postgres`, `B - mysql`. The name is the target's identity, so choose it for the reader: comparing two Postgres-wire databases, name them `postgres` and `cockroach` rather than anything driver-shaped, since both would otherwise be indistinguishable.

## Cluster Configs (Distributed Runners)

When the user wants to run workloads across multiple agents (pods, nodes, clouds, or regions) with coordinated stages and global QPS control, generate a config for use with `edg cluster`. Requires a CockroachDB instance for coordination.

### How cluster configs differ from regular configs

- **Same config format**: Cluster configs use the same edg-lang format as regular configs. The coordinator distributes the config blob to agents.
- **Stages drive coordination**: When stages are defined, the coordinator orchestrates stage transitions across all agents.
- **QPS is global**: A stage's `qps` value is the total across all agents. The coordinator divides it evenly: `per_agent_qps = ceil(total_qps / active_agent_count)`. For `qps: signal(...)`, the curve itself is run-wide: each agent samples it locally and divides by the live agent count, so a rebalance changes the divisor rather than pushing a new rate.
- **Workers are per-agent**: The `workers` value in each stage is the number of concurrent workers *on each agent*, not the global total.
- **Region labels**: Each agent has a `--region` flag. All Prometheus metrics include a `region` label for per-region dashboards.

### Usage

```sh
# Start coordinator
edg cluster coordinator --crdb-url "postgres://root@localhost:26257/edg_cluster?sslmode=disable"

# Start agents in different regions
edg cluster agent --crdb-url "..." --region us-east
edg cluster agent --crdb-url "..." --region eu-west

# Submit workload
edg cluster submit \
  --target-url "postgres://root@localhost:26257?sslmode=disable" \
  --config workload.edg \
  --duration 5m \
  --workers 10 \
  --regions us-east,eu-west \
  --stream
```

- The coordinator listens on `--port` (default `3001`); every client command reaches it with `--coordinator-url` (default `http://localhost:3001`). Start it with `--token` and the coordinator requires that token in an `Edg-Cluster-Token` header, which every agent and client then passes with its own `--token`
- `--sections up,seed,run` narrows what a submitted job runs, and must include `run`. Without it the job runs every section the config defines
- `edg cluster status [job-id]`, `stream <job-id>`, `cancel <job-id>`, `agents` and `reset` are the rest of the client; `reset` clears coordination state when a run has left it wedged

## Running Configs on a Job Server

For a long run on a machine the user isn't sitting at, `edg jobs` is the single-host version of a cluster: an HTTP server that accepts configs and runs them.

```sh
edg jobs serve --token "$EDG_JOBS_TOKEN"                 # port 3000
edg jobs submit --config workload.edg --url "$URL" -d 1h -w 20 --token "$EDG_JOBS_TOKEN"
edg jobs stream --all                                     # live progress, every running job
edg jobs status                                           # one job, or all of them
edg jobs cancel <id>
edg jobs health
```

- Clients point elsewhere with `-s/--server` (default `http://localhost:3000`). A server started with `--token` wants it back in the `Edg-Jobs-Token` header, which `--token` on each client sets
- The server's own environment was fixed when it started, so a config reading `env()` needs `--env KEY=VALUE` or `--env-file` **on the submit**, not on the server. Without them, every `coalesce(env_nil('...'), default)` quietly takes its default
- `--sections` works here too, for submitting a config but running only part of its lifecycle
