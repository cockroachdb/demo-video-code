DROP FUNCTION outliers;
DROP FUNCTION top_n_lookalikes;
DROP FUNCTION friend_recommendations;
DROP FUNCTION product_recommendations;

DROP TRIGGER vectorize_customer_b_iu ON customer;
DROP FUNCTION vectorize_customer_b_iu;

SET sql_safe_updates = false;

DROP INDEX customer_vec_idx;
ALTER TABLE customer DROP COLUMN vec;

SET CLUSTER SETTING feature.vector_index.enabled = false;

DROP FUNCTION vectorize_customer;
DROP FUNCTION normalize_location;
DROP FUNCTION normalize_date_of_birth;