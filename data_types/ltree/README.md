### Introduction

`LTREE` stores a path through a hierarchy as a single column value. A path is a sequence of labels separated by dots:

```
company.projects.project_a.code.backend
```

CockroachDB represents an `LTREE` as an array of labels, so a path can be indexed, compared, and sliced without joining a table to itself or walking a parent/child chain in application code.

The operator that does most of the work is `<@` ("is a descendant of"). `a <@ b` is true when `b` is a prefix of `a`, so one predicate matches an entire subtree:

```mermaid
flowchart TD
  c[company] --> p[company.projects]
  p --> pa[company.projects.project_a]
  pa --> code[company.projects.project_a.code]
  code --> be[company.projects.project_a.code.backend]
  c --> hr[company.hr]
```

`'company.projects.project_a.code.backend' <@ 'company.projects'` is true. `... <@ 'company.hr'` is false.

Anything shaped like a tree is a candidate: permissions, bills of materials, org charts, file systems, product categories, and geography. This demo covers three of them, and the third combines `LTREE` with `REGIONAL BY ROW` so the hierarchy also decides where a row physically lives.

### Ways to store a tree

There are three common ways to express a hierarchy in relational tables and each works well for different queries. Take this example:

```
company
├── projects
│   └── project_a
└── hr
```

#### Adjacency list

Each row points at its parent.

| id | name | parent_id |
|----|------|-----------|
| 1 | company | `NULL` |
| 2 | projects | 1 |
| 3 | project_a | 2 |
| 4 | hr | 1 |

Smallest storage, and moving a node is a single-row `UPDATE`. But anything deeper than one level needs a recursive CTE, which walks the tree one level at a time. Use it when you only need a node's immediate children.

#### Closure table

The nodes live in a table of their own, with no parent reference.

| id | name |
|----|------|
| 1 | company |
| 2 | projects |
| 3 | project_a |
| 4 | hr |

A second table stores the ancestor/descendant pairs, including each node paired with itself (note that names are shown here instead of ids for readability).

| ancestor | descendant | depth |
|----------|------------|-------|
| company | company | 0 |
| company | projects | 1 |
| company | project_a | 2 |
| company | hr | 1 |
| projects | projects | 0 |
| projects | project_a | 1 |
| project_a | project_a | 0 |
| hr | hr | 0 |

Every query becomes a flat lookup. A subtree is simply `WHERE ancestor = 'projects'`, a path to the root is `WHERE descendant = 'project_a' ORDER BY depth DESC` (the ancestor rows, ordered root-first), for direct children add `AND depth = 1`.

The downside is write amplification. Rows scale with nodes * depth, and moving a node with a thousand descendants rewrites thousands of rows. Use closure tables for huge, read-heavy trees that almost never change.

#### LTREE

The path to a node *is* the value.

| path | name |
|------|------|
| `company` | Company Root |
| `company.projects` | Projects |
| `company.projects.project_a` | Project A |
| `company.hr` | Human Resources |

One row per node, one index, and subtree reads are simply prefix tests (`<@` rather than a join or recursion). Roll-ups by level come free via `subpath`. Moving a subtree rewrites the path of every descendant, so it sits between the other two on write cost: cheaper than a closure table, dearer than a `parent_id`.

| | adjacency list | closure table | LTREE |
|---|---|---|---|
| read a subtree | recursive CTE | one index scan | one index scan |
| direct children | one index scan | one index scan | prefix + depth check |
| roll up by level | recursive CTE | join on `depth` | `subpath` |
| storage | one row per node | nodes * depth | one row per node |
| move a subtree | one `UPDATE` | rewrite every pair | rewrite every descendant path |

The rest of this demo uses `LTREE`, because the queries below are all subtree-shaped.

...and because this is an `LTREE` demo.

### Prerequisites

* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html) (for the `cockroach` CLI)

### Setup

Start a 9-node demo cluster spread across three regions. The first two sections only need one node, the third needs the regions.

``` sh
cockroach demo \
  --insecure \
  --no-example-database \
  --nodes 9 \
  --demo-locality=region=eu-central-1,zone=a:region=us-east-1,zone=a:region=ap-south-1,zone=a:region=eu-central-1,zone=b:region=us-east-1,zone=b:region=ap-south-1,zone=b:region=eu-central-1,zone=c:region=us-east-1,zone=c:region=ap-south-1,zone=c
```

Everything below runs in the SQL shell you'll get from running `cockroach demo`.

### Demo 1: Permissions

Permissions are granted against a node in the tree and inherited by everything under it. Without `LTREE`, you'd need a recursive CTE per check. With `LTREE`, it's just a prefix test.

``` sql
CREATE TABLE employee (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "email" TEXT NOT NULL
);

CREATE TABLE resources (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "path" LTREE NOT NULL,
  "name" TEXT NOT NULL,
  "resource_type" TEXT,

  INDEX idx_resources_path ("path")
);

CREATE TYPE permission_level AS ENUM ('view', 'comment', 'edit', 'owner');

CREATE TABLE permissions (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "employee_id" UUID NOT NULL REFERENCES employee(id),
  "path" LTREE NOT NULL,
  "permission" permission_level NOT NULL,

  INDEX id_permissions_employeed_id_path ("employee_id", "path") STORING ("permission")
);
```

Permissions are stored against a path rather than a resource id. One row covers a whole subtree, however big it grows later.

``` sql
INSERT INTO employee (id, email) VALUES
  ('00000000-0000-0000-0000-000000000000', 'all@acme.com'),
  ('d29645a8-56a2-4a7f-86e7-0c394b36a293', 'hr@acme.com'),
  ('0832c957-8977-4176-88f9-d860e9f5f2ee', 'secops@acme.com'),
  ('00ff6ff1-2c5e-4c26-8de2-b5bece94dab3', 'program@acme.com'),
  ('f425c43d-767c-4359-8fd0-2acdd49f2118', 'product_a@acme.com'),
  ('a91681c3-9bbe-4f7b-a418-a79375cde906', 'dev_a@acme.com'),
  ('4a6fcf3a-75d9-4de2-bad1-9df46a5590d9', 'dev_b@acme.com'),
  ('40f8b132-60bf-499e-b83c-c5fb67cc6c6f', 'design_a@acme.com'),
  ('585b3395-7c87-42c9-b39f-1387b3be5726', 'design_b@acme.com');

INSERT INTO resources (path, name, resource_type) VALUES
  ('company', 'Company Root', 'root'),
  ('company.projects', 'Projects', 'folder'),
  ('company.projects.project_a', 'Project A', 'folder'),
  ('company.projects.project_a.designs', 'Design Files', 'folder'),
  ('company.projects.project_a.code', 'Source Code', 'folder'),
  ('company.projects.project_a.code.frontend', 'Source Code', 'folder'),
  ('company.projects.project_a.code.backend', 'Source Code', 'folder'),
  ('company.projects.project_b', 'Project B', 'folder'),
  ('company.projects.project_b.designs', 'Design Files', 'folder'),
  ('company.projects.project_b.code', 'Source Code', 'folder'),
  ('company.projects.project_b.code.frontend', 'Source Code', 'folder'),
  ('company.projects.project_b.code.backend', 'Source Code', 'folder'),
  ('company.hr', 'Human Resources', 'folder'),
  ('company.hr.policies', 'HR Policies', 'folder'),
  ('company.hr.policies.handbook', 'Employee Handbook', 'file');

INSERT INTO permissions (employee_id, path, permission) VALUES
  ('0832c957-8977-4176-88f9-d860e9f5f2ee', 'company', 'owner'),
  ('00ff6ff1-2c5e-4c26-8de2-b5bece94dab3', 'company.projects', 'owner'),
  ('f425c43d-767c-4359-8fd0-2acdd49f2118', 'company.projects.project_a', 'owner'),
  ('a91681c3-9bbe-4f7b-a418-a79375cde906', 'company.projects.project_a.code', 'edit'),
  ('4a6fcf3a-75d9-4de2-bad1-9df46a5590d9', 'company.projects.project_b.code', 'edit'),
  ('40f8b132-60bf-499e-b83c-c5fb67cc6c6f', 'company.projects.project_a.designs', 'edit'),
  ('585b3395-7c87-42c9-b39f-1387b3be5726', 'company.projects.project_a.designs', 'edit'),
  ('d29645a8-56a2-4a7f-86e7-0c394b36a293', 'company.hr', 'owner'),
  ('00000000-0000-0000-0000-000000000000', 'company.hr.policies', 'view');
```

Find everything a user can access (including what they inherit from higher-level permissions).

``` sql
SELECT
  r.path,
  r.name,
  r.resource_type,
  p.permission,
  CASE
    WHEN r.path = p.path THEN false
    ELSE true
  END AS inherited
FROM "resources" r
JOIN "permissions" p ON r.path <@ p.path
WHERE p.employee_id IN ('00000000-0000-0000-0000-000000000000', 'a91681c3-9bbe-4f7b-a418-a79375cde906')
ORDER BY r.path, p.employee_id, p.path DESC;
```

`dev_a` was granted `edit` on `company.projects.project_a.code` and comes back holding `frontend` and `backend` too, which marked as inherited.

Check a user's permissions to one resource. This is the query an API would run per request.

``` sql
-- Something the user can reach.
SELECT p.permission
FROM "permissions" p
WHERE p.employee_id IN ('00000000-0000-0000-0000-000000000000', 'a91681c3-9bbe-4f7b-a418-a79375cde906')
AND 'company.projects.project_a.code.backend' <@ p.path;

-- Something they can't.
SELECT p.permission
FROM "permissions" p
WHERE p.employee_id IN ('00000000-0000-0000-0000-000000000000', 'a91681c3-9bbe-4f7b-a418-a79375cde906')
AND 'company.projects.project_b.code' <@ p.path;
```

Moving a resource is a single `UPDATE` to its path. Every inherited permission follows it.

### Demo 2: Categorisation

Same idea, applied to a product catalogue. The category tree lives in one table and the product table contains each products category.

``` sql
CREATE TABLE product_category (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "path" LTREE NOT NULL,
  "name" TEXT NOT NULL,

  INDEX product_category_path ("path")
);

CREATE TABLE product (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "name" TEXT NOT NULL,
  "path" LTREE NOT NULL,
  "price" DECIMAL(10,2)
);

INSERT INTO product_category ("path", "name") VALUES
  ('electronics', 'Electronics'),
  ('electronics.computers', 'Computers'),
  ('electronics.computers.laptops', 'Laptops'),
  ('electronics.computers.laptops.gaming', 'Gaming Laptops'),
  ('electronics.computers.laptops.business', 'Business Laptops'),
  ('electronics.computers.desktops', 'Desktops'),
  ('electronics.phones', 'Phones'),
  ('electronics.phones.smartphones', 'Smartphones'),
  ('electronics.phones.feature_phones', 'Feature Phones'),
  ('home', 'Home & Garden'),
  ('home.furniture', 'Furniture'),
  ('home.furniture.living_room', 'Living Room');

INSERT INTO product ("name", "path", "price") VALUES
  ('ASUS ROG Strix', 'electronics.computers.laptops.gaming', 1499.99),
  ('Dell XPS 13', 'electronics.computers.laptops.business', 999.99),
  ('iPhone 15 Pro', 'electronics.phones.smartphones', 999.00),
  ('Apple iMac 24-inch', 'electronics.computers.desktops', 1299),
  ('MacBook Pro 14-inch', 'electronics.computers.laptops.business', 1599),
  ('Apple Mac mini', 'electronics.computers.desktops', 599),
  ('Nokia 3310', 'electronics.phones.feature_phones', 49.99),
  ('Jumbo Cord Sofa', 'home.furniture.living_room', 1299.99);
```

Drilling down a category page is the same query at four depths. The only thing that changes is the LTREE path.

``` sql
SELECT p.id, p.name
FROM product p
WHERE p.path <@ 'electronics'
ORDER BY p.name;

SELECT p.id, p.name
FROM product p
WHERE p.path <@ 'electronics.computers'
ORDER BY p.name;

SELECT p.id, p.name
FROM product p
WHERE p.path <@ 'electronics.computers.laptops'
ORDER BY p.name;

SELECT p.id, p.name
FROM product p
WHERE p.path <@ 'electronics.computers.laptops.business'
ORDER BY p.name;
```

### Demo 3: Geography, with Regional by Row

If the hierarchy starts with a continent, it already knows where the row belongs. A computed column turns the first label into a region, and `REGIONAL BY ROW` puts the data there.

``` sql
CREATE DATABASE roach_roast
  PRIMARY REGION 'eu-central-1'
  REGIONS 'us-east-1', 'ap-south-1';

USE roach_roast;

CREATE TABLE product_location (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "location" LTREE NOT NULL,
  "name" TEXT NOT NULL,
  "quantity" INTEGER NOT NULL,
  "price_per_kg" DECIMAL(10, 2) NOT NULL,

  "crdb_region" crdb_internal_region NOT NULL AS (
    CASE
      WHEN subpath("location", 1, 1) = 'emea' THEN 'eu-central-1'
      WHEN subpath("location", 1, 1) = 'amer' THEN 'us-east-1'
      WHEN subpath("location", 1, 1) = 'apac' THEN 'ap-south-1'
      ELSE 'eu-central-1'
    END
  ) STORED,

  INDEX idx_location ("location")
) LOCALITY REGIONAL BY ROW;
```

`subpath(location, 1, 1)` returns one label starting at offset 1 (offsets are zero-based), so `global.emea.uk.south.london` yields `emea`.

``` sql
INSERT INTO product_location ("location", "name", "quantity", "price_per_kg") VALUES
  ('global.emea.uk.south.london', 'Kenyan AA', 25, 40),
  ('global.emea.uk.south.london', 'Costa Rican Tarrazu', 27, 38),
  ('global.emea.uk.south.london', 'Sumatra Mandheling', 53, 49),

  ('global.emea.uk.north.liverpool', 'Kenyan AA', 15, 39),
  ('global.emea.uk.north.liverpool', 'Costa Rican Tarrazu', 8, 37),
  ('global.emea.uk.north.liverpool', 'Sumatra Mandheling', 47, 45),

  ('global.emea.uk.north.edinburgh', 'Kenyan AA', 20, 40),
  ('global.emea.uk.north.edinburgh', 'Costa Rican Tarrazu', 17, 38),
  ('global.emea.uk.north.edinburgh', 'Sumatra Mandheling', 44, 48),

  ('global.emea.nl.north.amsterdam', 'Kenyan AA', 35, 45),
  ('global.emea.nl.north.amsterdam', 'Costa Rican Tarrazu', 32, 41),
  ('global.emea.nl.north.amsterdam', 'Sumatra Mandheling', 52, 55),

  ('global.emea.nl.south.maastricht', 'Kenyan AA', 21, 45),
  ('global.emea.nl.south.maastricht', 'Costa Rican Tarrazu', 17, 40),
  ('global.emea.nl.south.maastricht', 'Sumatra Mandheling', 30, 54),

  ('global.amer.us.east.newyork', 'Kenyan AA', 40, 55),
  ('global.amer.us.east.newyork', 'Costa Rican Tarrazu', 35, 45),
  ('global.amer.us.east.newyork', 'Sumatra Mandheling', 90, 57),

  ('global.amer.us.west.oregon', 'Kenyan AA', 32, 53),
  ('global.amer.us.west.oregon', 'Costa Rican Tarrazu', 13, 43),
  ('global.amer.us.west.oregon', 'Sumatra Mandheling', 28, 55),

  ('global.amer.br.southeast.rio', 'Kenyan AA', 4, 58),
  ('global.amer.br.southeast.rio', 'Costa Rican Tarrazu', 220, 26),
  ('global.amer.br.southeast.rio', 'Sumatra Mandheling', 15, 51);
```

Show the region for each of the product's LTREE values.

``` sql
SELECT p.crdb_region, p.location
FROM product_location p
ORDER BY 1, 2;
```

The following queries widen the scope one level at a time by the LTREE path value in the `<@` test. First city level, then area, then country, then continent, and finally global. Each query still returns per-city totals (as defined by our grouping against `subpath(location, 4)`).

``` sql
SELECT
  subpath(location, 4) AS location,
  name,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global.emea.uk.north.liverpool'
GROUP BY subpath(location, 4), name
ORDER BY 1, 2;

SELECT
  subpath(location, 4) AS location,
  name,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global.emea.uk.north'
GROUP BY subpath(location, 4), name
ORDER BY 1, 2;

SELECT
  subpath(location, 4) AS location,
  name,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global.emea.uk'
GROUP BY subpath(location, 4), name
ORDER BY 1, 2;

SELECT
  subpath(location, 4) AS location,
  name,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global.emea'
GROUP BY subpath(location, 4), name
ORDER BY 1, 2;

SELECT
  subpath(location, 4) AS location,
  name,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global'
GROUP BY subpath(location, 4), name
ORDER BY 1, 2;
```

`subpath` also lets you group by a level in the middle of the path, skipping the ones above it.

``` sql
-- Total by country, ignoring continent.
SELECT
  subpath(location, 2, 1) AS country,
  SUM(quantity) AS total_quantity,
  SUM(quantity * price_per_kg) AS total_value
FROM product_location
WHERE location <@ 'global'
GROUP BY country
ORDER BY country;

-- Which cities hold the most stock.
SELECT
  subpath(location, 4, 1) AS city,
  SUM(quantity) AS total_quantity,
  ROUND(100.0 * SUM(quantity) / (SELECT SUM(quantity) FROM product_location), 2) AS pct_of_global_stock
FROM product_location
GROUP BY city
ORDER BY total_quantity DESC;
```

Because subtree is a parameter, the whole roll-up fits in one function that callers invoke at whatever level they care about.

``` sql
CREATE OR REPLACE FUNCTION get_product_location_summary(
  p_product_name TEXT,
  p_location LTREE
)
RETURNS TABLE (
    product_location_name TEXT,
    total_quantity INT,
    avg_price DECIMAL,
    min_price DECIMAL(10, 2),
    max_price DECIMAL(10, 2),
    total_value DECIMAL,
    num_locations INT
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    name,
    SUM(quantity)::INT,
    ROUND(AVG(price_per_kg), 2),
    MIN(price_per_kg),
    MAX(price_per_kg),
    SUM(quantity * price_per_kg),
    COUNT(*)
  FROM product_location
  WHERE location <@ p_location
  AND name = p_product_name
  GROUP BY name;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM get_product_location_summary('Kenyan AA', 'global');
SELECT * FROM get_product_location_summary('Kenyan AA', 'global.emea.uk');
```

### A handy "when to use LTREE" decision ... tree

```mermaid
flowchart TD
  start[Hierarchical data] --> depth{Query whole subtrees, or roll up by level?}
  depth -- No, only direct parent/child --> fk[Plain parent_id foreign key]
  depth -- Yes --> churn{Do nodes move between parents?}
  churn -- Rarely, and the tree is huge --> closure[Closure table]
  churn -- Yes, or the tree is modest --> ltree[LTREE]
```

`LTREE` wins where reads are subtree-shaped: "everything under here", "roll this up by level", "does this path sit under one I've been granted?". The biggest downside kicks in when you want to move very large subtrees because every descendant's path has to be rewritten.

### Teardown

The demo cluster is in-memory. Exit the SQL shell with `\q` or by typing "exit".

### Resources

* [LTREE documentation](https://www.cockroachlabs.com/docs/stable/ltree)
