WITH me AS (
  SELECT 
    id,
    gender,
    date_of_birth,
    EXTRACT(YEAR FROM AGE(date_of_birth::TIMESTAMPTZ)) as age,
    location
  FROM customer
  WHERE id = 'ea16ab34-44b5-44fc-94a0-50ee51f185e2'
),
similar_customers AS (
  SELECT 
    c.id,
    c.email,
    CASE WHEN c.gender = mp.gender THEN 1 ELSE 0 END as gender_match,
    CASE 
      WHEN ABS(EXTRACT(YEAR FROM AGE(c.date_of_birth::TIMESTAMPTZ)) - mp.age) <= 2 THEN 1.0::DECIMAL
      WHEN ABS(EXTRACT(YEAR FROM AGE(c.date_of_birth::TIMESTAMPTZ)) - mp.age) <= 5 THEN 0.7::DECIMAL
      WHEN ABS(EXTRACT(YEAR FROM AGE(c.date_of_birth::TIMESTAMPTZ)) - mp.age) <= 10 THEN 0.3::DECIMAL
      ELSE 0::DECIMAL
    END as age_similarity,
    CASE 
      WHEN c.location IS NOT NULL AND mp.location IS NOT NULL 
      THEN GREATEST(0, 1 - (ST_Distance(c.location, mp.location) / 50000))::DECIMAL
      ELSE 0::DECIMAL
    END as location_similarity
  FROM customer c
  CROSS JOIN me mp
  WHERE c.id != mp.id
),
scored_similar_customers AS (
  SELECT 
    id,
    email,
    gender_match,
    age_similarity,
    location_similarity,
    (gender_match * 0.3 + age_similarity * 0.4 + location_similarity * 0.3) as similarity_score
  FROM similar_customers
  WHERE (gender_match + age_similarity + location_similarity) > 0
),
similar_customer_purchases AS (
  SELECT 
    ssc.id as customer_id,
    ssc.similarity_score,
    p.id as purchase_id,
    pi.product_id,
    pi.quantity,
    p.ts as purchase_date
  FROM scored_similar_customers ssc
  JOIN purchase p ON p.customer_id = ssc.id
  JOIN purchase_item pi ON pi.purchase_id = p.id
  WHERE p.status IN ('payment_successful', 'dispatched')
  AND p.ts >= CURRENT_DATE - INTERVAL '6 months'
)
SELECT *
FROM (
  SELECT 
    pr.id as product_id,
    pr.name as product_name,
    pr.price,
    pr.info->>'category' as category,
    pr.info->>'age_group' as age_group,
    pr.info->>'gender' as gender,
    COUNT(DISTINCT scp.customer_id) as unique_buyers,
    SUM(scp.quantity) as total_quantity_sold,
    SUM(scp.quantity * scp.similarity_score) as weighted_popularity_score
  FROM similar_customer_purchases scp
  JOIN product pr ON pr.id = scp.product_id
  GROUP BY pr.id, pr.name, pr.price, pr.info
)
WHERE weighted_popularity_score >= 25
ORDER BY  weighted_popularity_score DESC, unique_buyers DESC
LIMIT 10;