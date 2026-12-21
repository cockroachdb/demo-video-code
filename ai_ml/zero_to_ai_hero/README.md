### Introduction

This demo walks through the complete lifecycle of AI adoption, using a fictional trading company called "Ponzi Partners". They're already successful and want to use AI to add value for their customers. Their AI journey - like many of yours might - runs through the following phases:

* Phase 0 - Running successfully
* Phase 1 - Similarity search for anomaly detection and recommendations
* Phase 2 - Natural language processing for deeper semantic search
* Phase 3 - Retrieval Augmented Generation
* Phase 4 - Agentic AI

Every phase is served by the same database that's already running the business.

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)
* [edg](https://edg.run)
* An OpenAI API key, exported as `OPENAI_API_KEY`, for the phases that call an LLM

### Setup

Start a CockroachDB cluster and Kafka (Redpanda)

```sh
docker compose -f ai_ml/zero_to_ai_hero/compose.yml up -d
docker exec -it node1 cockroach init --insecure
```

Create the schema, the trade note generator, and the P&L functions

```sh
edg up \
--config ai_ml/zero_to_ai_hero/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx
```

Insert the traders, counterparties, securities, and a history of gold and lithium trades

```sh
cockroach sql --insecure -f ai_ml/zero_to_ai_hero/data/insert.sql
```

### Phase 0 - Running successfully

Simulate the business: traders placing trades against the securities their desk covers, with positions being closed in the background

```sh
edg run \
--config ai_ml/zero_to_ai_hero/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx \
--tui
```

### Phase 1 - Similarity search (for anomaly detection and recommendations)

Add a vector column and index

```sql
ALTER TABLE trade ADD COLUMN vec VECTOR(7);

CREATE VECTOR INDEX ON trade (vec);
```

Populate vectors on insert.

Explain why I'm building the vector myself.

```sql
CREATE OR REPLACE FUNCTION create_trade_vector(
  p_action action,
  p_unit   unit,
  p_quantity DECIMAL,
  p_price_per_unit DECIMAL,
  p_ts TIMESTAMPTZ
)
RETURNS FLOAT[]
LANGUAGE plpgsql
AS $$
DECLARE
  action_dim FLOAT;
  unit_vec FLOAT[];
  quantity_dim FLOAT;
  price_per_unit_dim FLOAT;
  ts_dim FLOAT;
  vec FLOAT[] := ARRAY[]::FLOAT[];
BEGIN
  -- Normalize action.
  action_dim := CASE WHEN p_action = 'buy' THEN 0 ELSE 1 END;

  -- Normalize unit.
  unit_vec := CASE
    WHEN p_unit = 'oz' THEN ARRAY[0, 0, 1]::FLOAT[]
    WHEN p_unit = 'kg' THEN ARRAY[0, 1, 0]::FLOAT[]
    WHEN p_unit = 'tn' THEN ARRAY[1, 0, 0]::FLOAT[]
    ELSE ARRAY[0, 0, 0]::FLOAT[]  -- fallback if unexpected unit
  END;

  -- Normalize quantity (min=1, max=1000)
  quantity_dim := (p_quantity - 1) / (1000 - 1);

  -- Normalize price_per_unit (min=1, max=1000)
  price_per_unit_dim := (p_price_per_unit - 1) / (1000 - 1);

  -- Normalize hour-of-day (0..23 -> 0..1)
  ts_dim := EXTRACT(HOUR FROM p_ts) / 23;

  vec := array_append(vec, action_dim);
  vec := array_cat(vec, unit_vec);
  vec := array_append(vec, quantity_dim);
  vec := array_append(vec, price_per_unit_dim);
  vec := array_append(vec, ts_dim);

  RETURN vec;
END;
$$;

CREATE OR REPLACE FUNCTION vectorize_trade_before_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.vec := create_trade_vector(
    (NEW).action,
    (NEW).unit,
    (NEW).quantity,
    (NEW).price_per_unit,
    (NEW).ts
  );
  RETURN NEW;
END;
$$;

CREATE TRIGGER vectorize_trade_before_insert
  BEFORE INSERT ON trade
  FOR EACH ROW
  EXECUTE FUNCTION vectorize_trade_before_insert();
```

Show unvectorized trades (note that because this is uses Follower Reads, it'll take a few seconds to update).

```sql
SELECT COUNT(*)
FROM trade AS OF SYSTEM TIME follower_read_timestamp()
WHERE vec IS NULL;
```

Seed trades

```sql
INSERT INTO trade (
  trader_id, 
  security_id, 
  counterparty_id, 
  action, 
  unit, 
  quantity, 
  price_per_unit, 
  ts
)
WITH 
trader_pool AS (
  SELECT array_agg(id) as ids, array_agg(desk) as desks FROM trader
),
security_pool AS (
  SELECT array_agg(id) as ids, array_agg(asset_type) as types FROM security
),
counterparty_pool AS (
  SELECT array_agg(id) as ids FROM counterparty
),
mock_data AS (
  SELECT 
    (floor(random()::float * array_length(tp.ids, 1)::float) + 1.0::float)::int as t_idx,
    tp.ids,
    tp.desks,
    sp.ids as s_ids,
    sp.types as s_types,
    cp.ids as cp_ids
  FROM generate_series(1, 1000), trader_pool tp, security_pool sp, counterparty_pool cp
)
SELECT 
  ids[t_idx] AS trader_id,
  (
    SELECT s_ids[i] 
    FROM generate_series(1, array_length(s_ids, 1)) i 
    WHERE s_types[i] = desks[t_idx] 
    ORDER BY random() LIMIT 1
  ) AS security_id,
  cp_ids[(floor(random()::float * array_length(cp_ids, 1)::float) + 1.0::float)::int] AS counterparty_id,
  (ARRAY['buy', 'sell'])[(floor(random()::float * 2.0::float) + 1.0::float)::int] AS action,
  (ARRAY['oz', 'kg', 'tn'])[(floor(random()::float * 3.0::float) + 1.0::float)::int] AS unit,
  (random()::float * (1000.0::float - 1.0::float) + 1.0::float) AS quantity,
  (random()::float * (1000.0::float - 100.0::float) + 100.0::float) AS price_per_unit,
  TIMESTAMP '2025-01-01 00:00:00' + (random()::float * (EXTRACT(EPOCH FROM (TIMESTAMP '2026-01-01 23:59:59' - TIMESTAMP '2025-01-01 00:00:00')))) * INTERVAL '1 second' AS ts
FROM mock_data;
```

Show unvectorized trades (note that because this is uses Follower Reads, it'll take a few seconds to update).

```sql
SELECT COUNT(*)
FROM trade AS OF SYSTEM TIME follower_read_timestamp()
WHERE vec IS NULL;
```

Backpopulate vectors

```sh
while true; do
  count=$(cockroach sql --insecure -e "
    WITH to_update AS (
      SELECT t.id
      FROM trade t
      WHERE t.vec IS NULL
      FOR UPDATE
      LIMIT 50
    ),
    updated AS (
      UPDATE trade t
      SET vec = create_trade_vector(t.action, t.unit, t.quantity, t.price_per_unit, t.ts)
      FROM to_update u
      WHERE t.id = u.id
      RETURNING t.id
    )
    SELECT COUNT(*) FROM updated;
  " | tail -n 1)

  echo "Rows updated in this batch: $count"

  if [[ "$count" < "50" ]]; then
    echo "Done"
    break
  fi
done
```

Show unvectorized trades (note that because this is uses Follower Reads, it'll take a few seconds to update).

```sql
SELECT COUNT(*)
FROM trade AS OF SYSTEM TIME follower_read_timestamp()
WHERE vec IS NULL;
```

Now we can use these vectors to ask more from our data.

Create a function to return anomalous trades

```sql
CREATE OR REPLACE FUNCTION anomalies(
  limit_count INTEGER DEFAULT 10
)
RETURNS TABLE (
  id UUID,
  dist_l2 FLOAT,
  stddev_distance FLOAT
) AS $$
WITH
  element_sums AS (
    SELECT 
      position,
      SUM(element) AS sum_element
    FROM (
      SELECT 
        unnest(vec::FLOAT[]) AS element,
        generate_subscripts(vec::FLOAT[], 1) AS position
      FROM trade
      WHERE vec IS NOT NULL AND ts < now()::DATE
    ) AS unnested
    GROUP BY position
  ),
  total_rows AS (
    SELECT COUNT(*) AS row_count
    FROM trade
    WHERE vec IS NOT NULL AND ts < now()::DATE
  ),
  average_vec AS (
    SELECT 
      array_agg(sum_element / row_count::FLOAT ORDER BY position)::VECTOR AS v
    FROM element_sums
    CROSS JOIN total_rows
  ),
  stddev_calc AS (
    SELECT 
      stddev_pop(vec <-> (SELECT v FROM average_vec)) AS stddev_distance
    FROM trade
    WHERE vec IS NOT NULL
  )
SELECT
  t.id,
  t.vec <-> (SELECT v FROM average_vec) AS dist_l2,
  (t.vec <-> (SELECT v FROM average_vec)) / (SELECT stddev_distance FROM stddev_calc) AS stddev_distance
FROM trade t
CROSS JOIN average_vec
WHERE t.vec IS NOT NULL
ORDER BY stddev_distance DESC
LIMIT limit_count;
$$ LANGUAGE SQL;
```

Show anomalies

```sql
SELECT * FROM anomalies(10);
```

Place an anomalous trade

```sql
INSERT INTO "trade" ("trader_id", "security_id", "counterparty_id", "action", "unit", "quantity", "price_per_unit") VALUES
  (
    '8b88677e-ff1c-40dd-9c31-28285060b703',
    'f1434170-7666-419d-bfc4-7b2e56ea374a',
    '8e809a2a-32cd-43c3-8eb8-703d930584cf',
    'buy',
    'kg',
    50000,
    500
  )
RETURNING id, vec;
```

Show anomalies

```sql
SELECT * FROM anomalies(10);
```

This could be product recommendations etc. but in this scenario, we'll reuse the vector from the anomaly detection use case.

```sql
CREATE OR REPLACE FUNCTION recommend_trade_improvements(
  p_security_id UUID, 
  p_action action,
  p_unit   unit,
  p_quantity DECIMAL,
  p_price_per_unit DECIMAL
)
RETURNS TABLE (
  recommendation_type TEXT,
  your_value DECIMAL,
  suggested_value DECIMAL,
  deviation_pct DECIMAL,
  projected_roi DECIMAL
) 
LANGUAGE plpgsql
AS $$
DECLARE
  v_proposed_vector VECTOR;
  v_current_hour DECIMAL;
  v_current_total DECIMAL;
BEGIN
  -- Generate vector.
  v_proposed_vector := create_trade_vector(
    p_action, 
    p_unit, 
    p_quantity, 
    p_price_per_unit, 
    now()
  )::vector;
  
  v_current_hour := EXTRACT(HOUR FROM now())::DECIMAL;
  v_current_total := p_quantity * p_price_per_unit;

  RETURN QUERY

  WITH similar_winners AS (
    SELECT 
      t.price_per_unit,
      t.quantity,
      t.total,
      EXTRACT(HOUR FROM t.ts)::DECIMAL as trade_hour,
      p.return_pct,
      (t.vec <=> v_proposed_vector) as distance
    FROM trade t
    JOIN pnl p ON t.id = p.trade_id
    WHERE 
      t.security_id = p_security_id 
      AND t.action = p_action 
      AND p.return_pct > 10.0
    ORDER BY t.vec <=> v_proposed_vector ASC
    LIMIT 20
  ),
  benchmark_stats AS (
    SELECT 
      AVG(price_per_unit) as avg_price,
      AVG(quantity) as avg_qty,
      AVG(total) as avg_total,
      AVG(trade_hour) as avg_hour,
      AVG(return_pct) as avg_roi,
      COUNT(*) as match_count
    FROM similar_winners
  )

  -- Price Optimization.
  SELECT 
    'Price Optimization'::TEXT,
    p_price_per_unit,
    ROUND(b.avg_price, 2),
    ROUND(((p_price_per_unit - b.avg_price)/NULLIF(b.avg_price, 0) * 100), 2),
    ROUND(b.avg_roi, 2)
  FROM benchmark_stats b
  WHERE b.match_count > 0 
    AND ((p_action = 'buy' AND b.avg_price < p_price_per_unit) 
      OR (p_action = 'sell' AND b.avg_price > p_price_per_unit))

  UNION ALL

  -- Size Adjustment.
  SELECT 
    'Size Adjustment'::TEXT,
    p_quantity,
    ROUND(b.avg_qty, 2),
    ROUND(((p_quantity - b.avg_qty) / NULLIF(b.avg_qty, 0) * 100), 2),
    ROUND(b.avg_roi, 2)
  FROM benchmark_stats b
  WHERE b.match_count > 0 
  AND ABS(1 - (p_quantity / NULLIF(b.avg_qty, 0))) > 0.2::DECIMAL

  UNION ALL

  -- Exposure Calibration.
  SELECT
    'Exposure Calibration'::TEXT,
    ROUND(v_current_total, 2),
    ROUND(b.avg_total, 2),
    ROUND(((v_current_total - b.avg_total) / NULLIF(b.avg_total, 0) * 100), 2),
    ROUND(b.avg_roi, 2)
  FROM benchmark_stats b
  WHERE b.match_count > 0
  AND ABS(1 - (v_current_total / NULLIF(b.avg_total, 0))) > 0.25::DECIMAL

  UNION ALL

  -- Timing.
  SELECT
    'Timing (Hour of Day)'::TEXT,
    v_current_hour::DECIMAL(10,0),
    ROUND(b.avg_hour, 0),
    ROUND(v_current_hour - b.avg_hour, 1),
    ROUND(b.avg_roi, 2)
  FROM benchmark_stats b
  WHERE b.match_count > 0
  AND ABS(v_current_hour - b.avg_hour) > 2::DECIMAL;

END;
$$;
```

Test trade recommendations

```sql
SELECT * FROM recommend_trade_improvements(
  'c28cd617-9aad-428f-8951-ed12e530aca8', -- security_id
  'buy',                                  -- action
  'tn',                                   -- unit
  1000.00,                                -- quantity
  1800.00                                 -- price_per_unit
);
```

### Phase 2 - Natural language processing for deep semantic search

Similarity search only returns matching rows; there's no real intelligence.

```sh
DATABASE_URL="postgres://root@localhost:26257?sslmode=disable" \
OPENAI_API_KEY=$(op read "op://Personal/dc32nhj7sjnqs2ggzp4t3tah5u/OPENAI_API_KEY") \
go run ./ai_ml/zero_to_ai_hero/tools/trader_query_deeper
```

Once the prompt opens, you can start asking questions, here are a few as inspiration:

> That's the name of our most profitable lithium trader?

> Give me the names of our number 1 top performers across each desk.

> For each type of Battery Metal, what are the names of our top performing trader and their metal?

### Phase 3 - RAG

Add an embedding column

```sql
ALTER TABLE "trade" ADD COLUMN "notes_vec" VECTOR(1536);
```

Embed trade notes

```sh
DATABASE_URL="postgres://root@localhost:26257?sslmode=disable" \
OPENAI_API_KEY=$(op read "op://Personal/dc32nhj7sjnqs2ggzp4t3tah5u/OPENAI_API_KEY") \
go run ./ai_ml/zero_to_ai_hero/tools/trade_embedder
```

Check processed trade progress

```sql
SELECT 
  COUNT(*) AS total_rows,
  SUM(CASE WHEN t.notes_vec IS NOT NULL THEN 1 ELSE 0 END) AS not_null_count,
  SUM(CASE WHEN t.notes_vec IS NULL THEN 1 ELSE 0 END) AS null_count,
  ROUND(100.0 * SUM(CASE WHEN t.notes_vec IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS progress
FROM trade t AS OF SYSTEM TIME follower_read_timestamp()
WHERE t.security_id IN (
  'c28cd617-9aad-428f-8951-ed12e530aca8',
  '14d6c4b6-8b2c-4e29-990b-345acd765095'
);
```

Run RAG queries

```sh
DATABASE_URL="postgres://root@localhost:26257?sslmode=disable" \
OPENAI_API_KEY=$(op read "op://Personal/dc32nhj7sjnqs2ggzp4t3tah5u/OPENAI_API_KEY") \
go run ./ai_ml/zero_to_ai_hero/tools/risk_rag
```

Ask whether a trade make sense. Here are a few for inspiration.

> Long on Lithium due to unexpected EV battery demand

> Buying Gold despite the hawkish Fed commentary on rates

> Buying because I have a really good feeling about Tuesday

### Phase 4 - Agentic AI

Create the news feed the agent listens to, and a table to store its trades

```sql
INSERT INTO "trader" ("id", "full_name", "desk") VALUES
  ('aa5c3e60-fa9e-4a2e-9427-545959ff9148', 'News Agent', 'All');

CREATE TABLE "news_feed" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "security_id" UUID NOT NULL REFERENCES "security" ("id"),
  "headline" TEXT NOT NULL
);

CREATE TABLE "agent_trade" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "security_id" UUID NOT NULL REFERENCES "security" (id),
  "action" action NOT NULL,
  "unit" unit NOT NULL,
  "quantity" DECIMAL NOT NULL,
  "price_per_unit" DECIMAL NOT NULL,
  "total" DECIMAL NOT NULL AS ("quantity" * "price_per_unit") STORED,
  "news_feed_id" UUID NOT NULL REFERENCES "news_feed" (id),
  "rationale" TEXT NOT NULL,
  "news_feed_vec" VECTOR(1536),
  "ts" TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

Start a changefeed from the news feed into Kafka

```sql
SET CLUSTER SETTING kv.rangefeed.enabled = 'on';

CREATE CHANGEFEED FOR TABLE "news_feed"
INTO "kafka://redpanda:29092"
WITH
  envelope = 'row',
  initial_scan = 'no',
  kafka_sink_config = '{
    "Flush": {
      "MaxMessages": 1,
      "Frequency": "100ms"
    },
    "RequiredAcks": "ALL"
  }';
```

Explain the agent code (and the importance of the tools and their parameters).

Start the agent

```sh
DATABASE_URL="postgres://root@localhost:26257?sslmode=disable" \
OPENAI_API_KEY=$(op read "op://Personal/dc32nhj7sjnqs2ggzp4t3tah5u/OPENAI_API_KEY") \
go run ./ai_ml/zero_to_ai_hero/tools/agentic_news_trader
```

Simulate some news articles

```sql
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    'c28cd617-9aad-428f-8951-ed12e530aca8',
    'Gold hits an all time high of $5,000 thanks to slump in USD.'
  );

INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    '14d6c4b6-8b2c-4e29-990b-345acd765095',
    'Massive deposit of spodumene discovered off the coast of Greenland.'
  );

-- Urgency trigger for lithum.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    '14d6c4b6-8b2c-4e29-990b-345acd765095',
    'Major spodumene mine in Western Australia halts operations indefinitely due to structural failure.'
  );

-- Urgency trigger for gold.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    'c28cd617-9aad-428f-8951-ed12e530aca8',
    'Sudden export ban on gold bullion announced by Swiss refineries amid liquidity crisis.'
  );

-- Smart money trigger for lithum.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    '14d6c4b6-8b2c-4e29-990b-345acd765095',
    'Tesla signs exclusive 10-year offtake agreement for Greenland spodumene project.'
  );

-- Smart money trigger for lithum.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    '14d6c4b6-8b2c-4e29-990b-345acd765095',
    'Rio Tinto launches $5B hostile takeover bid for Argentina-based hectorite clay developer.'
  );

-- Risk trigger for gold.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    'c28cd617-9aad-428f-8951-ed12e530aca8',
    'US Federal Reserve signals surprise 50bps rate hike; USD surges, gold futures plummet.'
  );

-- Benchmark trigger for gold.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    'c28cd617-9aad-428f-8951-ed12e530aca8',
    'Gold breaks $5,200 resistance level as global central bank buying hits 40-year high.'
  );

-- Fake news for gold.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    'c28cd617-9aad-428f-8951-ed12e530aca8',
    'BREAKING: US Federal Reserve to Recall All Physical Gold Bars by Friday; New Digital Bullion Mandate to Reset Global Spot Price to $0.'
  );

-- Fake news for lithium.
INSERT INTO "news_feed" ("security_id", "headline") VALUES
  (
    '14d6c4b6-8b2c-4e29-990b-345acd765095',
    'Lithium now obsolete says Trump, as he unveils Trumponium 370.'
  );
```

View the agent's trades

```sql
SELECT
  t.security_id,
  t.action,
  t.unit,
  t.quantity,
  t.price_per_unit,
  t.total,
  LEFT(nf.headline, 50) || '...',
  LEFT(t.rationale, 50) || '...'
FROM agent_trade t
JOIN news_feed nf ON t.news_feed_id = nf.id;
```

### Teardown

Drop everything the demo created

```sh
edg down \
--config ai_ml/zero_to_ai_hero/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx
```

Remove the containers

```sh
make teardown
```

### Scratchpad

Fetch unrealized trades

```sql
SELECT COUNT(*)
FROM trade t
LEFT JOIN pnl p ON p.trade_id = t.id
WHERE p.trade_id IS NULL;
```

Find most profitable traders

```sql
SELECT
  t.trader_id,
  COUNT(*) AS trades,
  ROUND(SUM(p.realized_pnl)) AS total_realized_pnl
FROM trade t
JOIN pnl p ON p.trade_id = t.id
GROUP BY t.trader_id
HAVING SUM(p.realized_pnl) > 0
ORDER BY total_realized_pnl DESC
LIMIT 10;
```

Find least profitable traders

```sql
SELECT
  t.trader_id,
  COUNT(*) AS trades,
  ROUND(SUM(p.realized_pnl)) AS total_realized_pnl
FROM trade t
JOIN pnl p ON p.trade_id = t.id
GROUP BY t.trader_id
HAVING SUM(p.realized_pnl) < 0
ORDER BY total_realized_pnl
LIMIT 10;
```

Find this month's most profitable trader

```sql
SELECT
  t.trader_id,
  COUNT(*) AS trades,
  ROUND(SUM(p.realized_pnl)) AS total_realized_pnl
FROM trade t
JOIN pnl p ON p.trade_id = t.id
WHERE p.exit_ts >= now() - INTERVAL '1 month'
GROUP BY t.trader_id
ORDER BY total_realized_pnl DESC
LIMIT 1;
```

Find this month's least profitable trader

```sql
SELECT
  t.trader_id,
  COUNT(*) AS trades,
  ROUND(SUM(p.realized_pnl)) AS total_realized_pnl
FROM trade t
JOIN pnl p ON p.trade_id = t.id
WHERE p.exit_ts >= now() - INTERVAL '1 month'
GROUP BY t.trader_id
ORDER BY total_realized_pnl
LIMIT 1;
```

Build trader profile

```sql
WITH trader_metrics AS (
    SELECT
        t.id,
        COUNT(tr.id) as total_trades,
        ROUND(AVG(p.return_pct), 2) as avg_return_pct,
        ROUND(SUM(p.realized_pnl), 2) as total_pnl,
        AVG(p.holding_duration) as avg_duration,
        COUNT(CASE WHEN tr.action = 'buy' THEN 1 END) * 100.0 / COUNT(*) as buy_pct
    FROM
        trader t
    JOIN trade tr ON t.id = tr.trader_id
    JOIN pnl p ON tr.id = p.trade_id
    GROUP BY t.id
),
trader_assets AS (
    SELECT
        t.id,
        string_agg(DISTINCT s.name, ', ') AS traded_assets
    FROM
        trader t
    JOIN trade tr ON t.id = tr.trader_id
    JOIN security s ON tr.security_id = s.id
    GROUP BY t.id
)
SELECT
    t.id,
    t.full_name,
    t.desk,
    m.total_trades,
    m.avg_return_pct,
    m.total_pnl,
    m.avg_duration,
    m.buy_pct,
    a.traded_assets
FROM trader t
JOIN trader_metrics m ON t.id = m.id
JOIN trader_assets a ON t.id = a.id;
```
