-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: RFM Segmentation
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-rfm-segmentation/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);

-- Create the view v_rfm_base
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;

-- Query v_rfm_base
SELECT *
FROM v_rfm_base
ORDER BY monetary DESC
LIMIT 5;

-- Join clean_orders and clean_order_items
SELECT o.buyer_id,
       count(*) AS wrong_frequency,
       count(DISTINCT o.order_id) AS frequency
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
  AND o.buyer_id IN (11, 1709, 702)
GROUP BY o.buyer_id
ORDER BY frequency DESC;

-- UNION ALL of two queries
SELECT 'recency days' AS metric,
       round(percentile_cont(0.25) WITHIN GROUP (ORDER BY recency_days)::numeric) AS p25,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY recency_days)::numeric) AS p50,
       round(percentile_cont(0.75) WITHIN GROUP (ORDER BY recency_days)::numeric) AS p75,
       round(percentile_cont(0.9) WITHIN GROUP (ORDER BY recency_days)::numeric) AS p90
FROM v_rfm_base
UNION ALL
SELECT 'orders',
       percentile_cont(0.25) WITHIN GROUP (ORDER BY frequency),
       percentile_cont(0.5) WITHIN GROUP (ORDER BY frequency),
       percentile_cont(0.75) WITHIN GROUP (ORDER BY frequency),
       percentile_cont(0.9) WITHIN GROUP (ORDER BY frequency)
FROM v_rfm_base
UNION ALL
SELECT 'money',
       round(percentile_cont(0.25) WITHIN GROUP (ORDER BY monetary)::numeric),
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY monetary)::numeric),
       round(percentile_cont(0.75) WITHIN GROUP (ORDER BY monetary)::numeric),
       round(percentile_cont(0.9) WITHIN GROUP (ORDER BY monetary)::numeric)
FROM v_rfm_base;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;

-- Window function ntile
SELECT r_plain,
       count(*) AS buyers,
       min(recency_days) AS min_days,
       max(recency_days) AS max_days
FROM (SELECT recency_days,
             ntile(5) OVER (ORDER BY recency_days) AS r_plain
      FROM v_rfm_base) AS t
GROUP BY r_plain
ORDER BY r_plain;

-- Window function ntile
SELECT r_score,
       count(*) AS buyers,
       min(recency_days) AS min_days,
       max(recency_days) AS max_days
FROM (SELECT recency_days,
             ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score
      FROM v_rfm_base) AS t
GROUP BY r_score
ORDER BY r_score;

-- Window function ntile
SELECT f_score,
       count(*) AS buyers,
       min(frequency) AS min_orders,
       max(frequency) AS max_orders
FROM (SELECT frequency,
             ntile(5) OVER (ORDER BY frequency) AS f_score
      FROM v_rfm_base) AS t
GROUP BY f_score
ORDER BY f_score;

-- Create the view v_rfm_segments
CREATE VIEW v_rfm_segments AS
WITH scored AS (
  SELECT buyer_id, recency_days, frequency, monetary,
         ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score,
         CASE WHEN frequency = 1 THEN 1
              WHEN frequency = 2 THEN 2
              WHEN frequency <= 4 THEN 3
              WHEN frequency <= 9 THEN 4
              ELSE 5 END AS f_score,
         ntile(5) OVER (ORDER BY monetary, buyer_id) AS m_score
  FROM v_rfm_base)
SELECT *,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
            WHEN r_score >= 3 THEN 'Potential'
            WHEN f_score >= 4 THEN 'At risk'
            WHEN f_score >= 2 THEN 'Needs attention'
            ELSE 'Lost' END AS segment
FROM scored;

-- Group v_rfm_segments
SELECT r_score,
       count(*) FILTER (WHERE f_score = 1) AS f1,
       count(*) FILTER (WHERE f_score = 2) AS f2,
       count(*) FILTER (WHERE f_score = 3) AS f3,
       count(*) FILTER (WHERE f_score = 4) AS f4,
       count(*) FILTER (WHERE f_score = 5) AS f5
FROM v_rfm_segments
GROUP BY r_score
ORDER BY r_score DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;
CREATE VIEW v_rfm_segments AS
WITH scored AS (
  SELECT buyer_id, recency_days, frequency, monetary,
         ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score,
         CASE WHEN frequency = 1 THEN 1
              WHEN frequency = 2 THEN 2
              WHEN frequency <= 4 THEN 3
              WHEN frequency <= 9 THEN 4
              ELSE 5 END AS f_score,
         ntile(5) OVER (ORDER BY monetary, buyer_id) AS m_score
  FROM v_rfm_base)
SELECT *,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
            WHEN r_score >= 3 THEN 'Potential'
            WHEN f_score >= 4 THEN 'At risk'
            WHEN f_score >= 2 THEN 'Needs attention'
            ELSE 'Lost' END AS segment
FROM scored;

-- Group v_rfm_segments
SELECT segment,
       count(*) AS buyers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS buyers_pct,
       round(sum(monetary)) AS revenue,
       round(100 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS revenue_pct,
       round(avg(monetary)) AS per_buyer
FROM v_rfm_segments
GROUP BY segment
ORDER BY revenue DESC;

-- Window function ntile
SELECT decile,
       count(*) AS buyers,
       round(sum(monetary)) AS revenue,
       round(100 * sum(sum(monetary)) OVER (ORDER BY decile)
             / sum(sum(monetary)) OVER (), 1) AS cumulative_pct
FROM (SELECT monetary,
             ntile(10) OVER (ORDER BY monetary DESC) AS decile
      FROM v_rfm_base) AS t
GROUP BY decile
ORDER BY decile;

-- Group v_rfm_segments
SELECT CASE WHEN frequency = 1 THEN 'one order'
            ELSE 'repeat buyer' END AS kind,
       count(*) AS buyers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS buyers_pct,
       round(sum(monetary)) AS revenue,
       round(100 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS revenue_pct,
       round(avg(monetary), 2) AS per_buyer
FROM v_rfm_segments
GROUP BY 1
ORDER BY buyers;

-- Join v_rfm_segments and buyers_clean
SELECT coalesce(b.acquisition_channel, '(none)') AS channel,
       count(*) AS buyers,
       round(100.0 * count(*) FILTER (WHERE s.segment = 'Champions') / count(*), 1) AS champions_pct,
       round(100.0 * count(*) FILTER (WHERE s.segment = 'Lost') / count(*), 1) AS lost_pct,
       round(sum(s.monetary) / count(*)) AS revenue_per_buyer
FROM v_rfm_segments AS s
JOIN buyers_clean AS b USING (buyer_id)
GROUP BY 1
ORDER BY champions_pct DESC;
