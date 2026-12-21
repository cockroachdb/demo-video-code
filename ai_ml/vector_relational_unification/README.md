### Introduction

This demo compares two ways of adding vector search to an e-commerce application:

* A dedicated vector store alongside the relational database, fed by a changefeed, a Kafka topic, and an ETL pipeline, with a separate search application in front of it.

* Using CockroachDB as both the relational source of truth and a vector store. A `VECTOR` column on the `customer` table, kept up to date by a trigger, and a handful of SQL functions that join vector similarity to the relational data that's already there.

### Prerequisites

* [Docker](https://docs.docker.com/get-started/get-docker/)
* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)
* [edg](https://edg.run)
* Python 3

Install the Python requirements

```sh
python3 -m pip install -r ai_ml/vector_relational_unification/requirements.txt
```

### Setup

Start CockroachDB, Kafka (Redpanda), and ChromaDB

```sh
docker compose -f ai_ml/vector_relational_unification/compose.yml up -d
docker exec -it node1 cockroach init --insecure
```

Create the schema

```sh
edg up \
--config ai_ml/vector_relational_unification/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx
```

Insert the product catalogue, a known customer (me), and my purchase history

```sh
cockroach sql --insecure \
-f ai_ml/vector_relational_unification/data/insert.sql
```

Generate the rest of the customers

```sh
edg seed \
--config ai_ml/vector_relational_unification/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx
```

### Demo - a dedicated vector store

Run the ETL pipeline, which reads customer changes from Kafka, vectorizes them, and writes them to ChromaDB

```sh
python3 ai_ml/vector_relational_unification/apps/pipeline.py
```

Run the search app, which queries ChromaDB for similar customers

```sh
python3 ai_ml/vector_relational_unification/apps/search.py
```

Create the changefeed that feeds the pipeline

```sql
SET CLUSTER SETTING kv.rangefeed.enabled = true;

CREATE CHANGEFEED FOR TABLE customer INTO 'kafka://kafka:29092'
WITH
  kafka_sink_config = '{
    "flush_interval_ms": 100,
    "flush_max_messages": 100,
    "batch_size": 50,
    "linger_ms": 100
  }';
```

Run the workload: customers browsing, basketing, checking out, and checking their orders, plus a payment provider and a dispatcher

```sh
edg run \
--config ai_ml/vector_relational_unification/workload.edg \
--url "postgres://root@localhost:26257?sslmode=disable" \
--driver pgx \
--tui
```

Ask the search app for customers similar to me

```sh
curl -s "http://localhost:3000/search?customer_id=ea16ab34-44b5-44fc-94a0-50ee51f185e2&n_results=10" | jq
```

To get to this point, we've needed:

* An ETL pipeline, a Kafka topic, a search application, and a separate database to develop, deploy, maintain, and secure
* An additional programming language
* A schema change in multiple applications every time the customer shape changes

...and it only returns similar *customers*. To turn those into product recommendations, you still have to go back to the database:

```sh
cockroach sql --insecure \
-f ai_ml/vector_relational_unification/queries/product_recommendations.sql
```

It's space efficient, but not computationally efficient. It scans every customer and builds intermediate scores along the way. Worse, the weights, the age bands, and distance cutoff are all hard-coded, so "similar" means whatever we'd hand-rolled the SQL to mean. And besides, that's a lot of SQL to keep in step with the schema.

### Demo - one database

Stop both Python applications and cancel the changefeed

```sql
SET allow_unsafe_internals = true;

CANCEL JOBS (
  SELECT job_id
  FROM crdb_internal.jobs
  WHERE job_type = 'CHANGEFEED' AND status = 'running'
);
```

Add the vector column, the functions that build the vector, the trigger that keeps it current, and the recommendation functions

```sh
cockroach sql --insecure \
-f ai_ml/vector_relational_unification/data/create_customer_vector.sql
```

New customers are vectorized on the way in

```sql
INSERT INTO customer (id, email, gender, date_of_birth, location) VALUES
(
  '14ace5fa-3539-4931-947e-d3ce6f4a0414',
  'kacierussel@kertzmann.net',
  'female',
  '1931-01-23',
  st_point(48.113953, 14.020224)
) RETURNING vec;
```

Backfill the customers that were already there

```sh
while true; do
  count=$(cockroach sql --insecure -e "
    WITH to_update AS (
      SELECT id
      FROM customer
      WHERE vec IS NULL
      FOR UPDATE
      LIMIT 10
    ),
    updated AS (
      UPDATE customer c
      SET vec = vectorize_customer(c.gender, c.date_of_birth, c.location)
      FROM to_update u
      WHERE c.id = u.id
      RETURNING c.id
    )
    SELECT COUNT(*) FROM updated;
  " | tail -n 1)

  echo "Rows updated in this batch: $count"

  if [[ "$count" == "0" ]]; then
    echo "No more rows to update. Exiting."
    break
  fi

  sleep 0.1
done
```

Then make the column non-nullable

```sql
ALTER TABLE customer ALTER COLUMN vec SET NOT NULL;
```

View products that people like me are buying

```sql
SELECT * FROM product_recommendations('ea16ab34-44b5-44fc-94a0-50ee51f185e2', 20);
```

Using vectors directly within CockroachDB removes the need for a pipeline, a second database, and the applications that were feeding it. The products recommended update in real time as purchasing trends change.

The same vector can be used elsewhere, too. For example, the following shows customers I might want to be friends with (if the site had a social element).

```sql
SELECT * FROM friend_recommendations('ea16ab34-44b5-44fc-94a0-50ee51f185e2', 20);
```

Customers who look like the top 10 spenders, and are therefore worth reaching out to.

```sql
SELECT * FROM top_n_lookalikes(10);
```

Customers who behave differently from everyone else.

```sql
SELECT * FROM outliers(10);
```

### Teardown

Remove the vector column, trigger, and functions, leaving the relational schema as it was

```sh
cockroach sql --insecure \
-f ai_ml/vector_relational_unification/data/delete_customer_vector.sql
```

Remove everything

```sh
make teardown
```
