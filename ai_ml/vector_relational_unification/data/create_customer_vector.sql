---------------
-- Functions --
---------------

CREATE OR REPLACE FUNCTION normalize_date_of_birth(
  dob     TIMESTAMPTZ,
  min_age REAL DEFAULT 0.0,
  max_age REAL DEFAULT 100.0
)
RETURNS DECIMAL
LANGUAGE plpgsql
AS $$
DECLARE
  age_interval INTERVAL;
  age_in_years REAL;
BEGIN
  age_interval := AGE(dob);
  
  age_in_years := EXTRACT(YEAR FROM age_interval) + 
                  EXTRACT(MONTH FROM age_interval) / 12.0 + 
                  EXTRACT(DAY FROM age_interval) / 365.25;
  
  RETURN (age_in_years - min_age) / (max_age - min_age);
END;
$$;

CREATE OR REPLACE FUNCTION normalize_location(
  geom GEOMETRY(POINT)
)
RETURNS FLOAT[]
LANGUAGE plpgsql
AS $$
DECLARE
  lat FLOAT;
  lon FLOAT;
  lat_rad FLOAT;
  lon_rad FLOAT;
  x FLOAT;
  y FLOAT;
BEGIN
  lat := ST_Y(geom);
  lon := ST_X(geom);
  
  lat_rad := lat * PI() / 180.0;
  lon_rad := lon * PI() / 180.0;
  
  RETURN ARRAY[
    COS(lat_rad) * COS(lon_rad),
    COS(lat_rad) * SIN(lon_rad)
  ];
END;
$$;

CREATE OR REPLACE FUNCTION vectorize_customer(gender gender, date_of_birth DATE, location GEOMETRY)
RETURNS VECTOR LANGUAGE plpgsql AS $$
DECLARE
  gender_vec FLOAT[];
  date_of_birth_dim FLOAT;
  loco_vec FLOAT[];
  vec FLOAT[];
BEGIN
  gender_vec := CASE
    WHEN gender = 'male' THEN ARRAY[0, 0, 1]
    WHEN gender = 'trans-male' THEN ARRAY[0, 0, 1]
    WHEN gender = 'female' THEN ARRAY[0, 1, 0]
    WHEN gender = 'trans-female' THEN ARRAY[0, 1, 0]
    WHEN gender = 'non-binary' THEN ARRAY[1, 0, 0]
  END;

  date_of_birth_dim := normalize_date_of_birth(date_of_birth::TIMESTAMPTZ, 18, 100);

  loco_vec := normalize_location(location);

  vec := array_cat(vec, gender_vec);
  vec := array_append(vec, date_of_birth_dim);
  vec := array_cat(vec, loco_vec);

  RETURN vec;
END;
$$;

------------
-- Alters --
------------

SET CLUSTER SETTING feature.vector_index.enabled = true;

ALTER TABLE customer ADD COLUMN vec VECTOR(6);

SET sql_safe_updates = false;

CREATE VECTOR INDEX ON customer ("vec");

--------------
-- Triggers --
--------------

CREATE OR REPLACE FUNCTION vectorize_customer_b_iu()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.vec = vectorize_customer(
    (NEW).gender,
    (NEW).date_of_birth,
    (NEW).location
  );

  RETURN NEW;
END;
$$;

CREATE TRIGGER vectorize_customer_b_iu
  BEFORE INSERT OR UPDATE ON customer
  FOR EACH ROW
  EXECUTE FUNCTION vectorize_customer_b_iu();

---------------------
-- Recommendations --
---------------------

CREATE OR REPLACE FUNCTION product_recommendations(customer_id_in UUID, n_in INT)
RETURNS TABLE (product_name TEXT, score DECIMAL, purchased_quantity INT)
LANGUAGE SQL AS $$
  WITH
    customer_vec AS (
      SELECT vec FROM customer WHERE id = customer_id_in
    ),
    nearest_customers AS (
      SELECT c.id AS customer_id, (c.vec <-> cv.vec)::DECIMAL AS distance_score
      FROM customer c
      CROSS JOIN customer_vec cv
      WHERE c.id != customer_id_in
        AND (c.vec <-> cv.vec) < 0.5
      ORDER BY c.vec <-> cv.vec
      LIMIT n_in
    ),
    customer_purchases AS (
      SELECT DISTINCT pi.product_id
      FROM purchase p
      JOIN purchase_item pi ON p.id = pi.purchase_id
      WHERE p.customer_id = customer_id_in
    ),
    neighbor_products AS (
      SELECT
        nc.customer_id,
        nc.distance_score,
        pi.product_id,
        pi.quantity
      FROM nearest_customers nc
      JOIN purchase p ON p.customer_id = nc.customer_id
      JOIN purchase_item pi ON pi.purchase_id = p.id
      LEFT JOIN customer_purchases cp ON pi.product_id = cp.product_id
      WHERE cp.product_id IS NULL
    )
  SELECT
    pr.name,
    MIN(np.distance_score)::DECIMAL(10, 6) AS score,
    SUM(np.quantity)::INT AS total_quantity
  FROM neighbor_products np
  JOIN product pr ON np.product_id = pr.id
  GROUP BY pr.name
  ORDER BY score, total_quantity DESC
  LIMIT n_in;
$$;

CREATE OR REPLACE FUNCTION friend_recommendations(customer_id_in UUID, n_in INT)
RETURNS TABLE (gender gender, age_diff DECIMAL, distance_km DECIMAL, score DECIMAL)
LANGUAGE SQL AS $$
  WITH
    customer_vec AS (
      SELECT
        "gender",
        "date_of_birth",
        "location",
        "vec"
      FROM customer WHERE id = 'ea16ab34-44b5-44fc-94a0-50ee51f185e2'
    ),
    nearest_customers AS (
      SELECT
        c.gender,
        c.date_of_birth - cv.date_of_birth AS age_diff,
        st_distance(cv.location, c.location) AS distance_km,
        (c.vec <-> cv.vec)::DECIMAL AS score
      FROM customer c
      CROSS JOIN customer_vec cv
      WHERE c.id != 'ea16ab34-44b5-44fc-94a0-50ee51f185e2'
        AND (c.vec <-> cv.vec) < 0.5
      ORDER BY c.vec <-> cv.vec
      LIMIT n_in
    )
  SELECT
    gender,
    ROUND(age_diff / 365.25) age_diff,
    distance_km::DECIMAL(10, 6),
    score::DECIMAL(10, 6)
  FROM nearest_customers
  ORDER BY score;
$$;

CREATE OR REPLACE FUNCTION top_n_lookalikes(n_in INT)
RETURNS TABLE (email TEXT, distance DECIMAL)
LANGUAGE SQL AS $$
  WITH top_customers AS (
    SELECT customer_id
    FROM purchase
    WHERE status IN ('payment_successful', 'dispatched')
    GROUP BY customer_id
    ORDER BY SUM(total) DESC
    LIMIT 10
  ),
  element_sums AS (
    SELECT 
      position,
      SUM(element) AS sum_element
    FROM (
      SELECT 
        unnest(vec::FLOAT[]) AS element,
        generate_subscripts(vec::FLOAT[], 1) AS position
      FROM customer
      WHERE id IN (SELECT customer_id FROM top_customers)
    ) AS unnested
    GROUP BY position
  ),
  total_rows AS (
    SELECT COUNT(*) AS row_count
    FROM customer
    WHERE id IN (SELECT customer_id FROM top_customers)
  ),
  average_vec AS (
    SELECT 
      array_agg(sum_element / row_count::FLOAT ORDER BY position)::VECTOR AS v
    FROM element_sums
    CROSS JOIN total_rows
  )
  SELECT
    c.email,
    (c.vec <=> (SELECT v FROM average_vec))::DECIMAL(10, 6) AS distance
  FROM customer c
  WHERE c.id NOT IN (SELECT customer_id FROM top_customers)
  ORDER BY distance ASC
  LIMIT n_in;
$$;

CREATE OR REPLACE FUNCTION outliers(n_in INT)
RETURNS TABLE (id UUID, email TEXT, avg_distance FLOAT)
LANGUAGE SQL AS $$
  WITH customer_uniqueness AS (
    SELECT 
      c1.id,
      c1.email,
      AVG(c1.vec <-> c2.vec) as avg_distance_to_others
    FROM customer c1
    CROSS JOIN customer c2
    WHERE c1.id != c2.id
    GROUP BY c1.id, c1.email
  )
  SELECT 
    id,
    email,
    avg_distance_to_others
  FROM customer_uniqueness
  ORDER BY avg_distance_to_others DESC
  LIMIT n_in;
$$;