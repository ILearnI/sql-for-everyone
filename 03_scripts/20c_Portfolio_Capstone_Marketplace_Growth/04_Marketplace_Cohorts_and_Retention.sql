-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Cohorts and Retention
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-cohorts-and-retention/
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

-- LEFT JOIN of clean_orders and buyers_clean, A CTE
WITH first_order AS (
  SELECT buyer_id,
         date_trunc('month', min(order_date))::date AS first_month
  FROM clean_orders
  WHERE status = 'delivered'
  GROUP BY buyer_id)
SELECT to_char(b.signup_date, 'YYYY-MM') AS signup_month,
       count(*) AS signups,
       count(f.buyer_id) AS ever_ordered,
       count(*) FILTER (WHERE f.first_month = date_trunc('month', b.signup_date)::date) AS same_month
FROM buyers_clean AS b
LEFT JOIN first_order AS f USING (buyer_id)
GROUP BY 1
ORDER BY 1
LIMIT 6;

-- Join buyers_clean and clean_orders and first_order, A CTE
WITH signed AS (
  SELECT date_trunc('month', signup_date)::date AS month,
         count(*) AS signups
  FROM buyers_clean
  GROUP BY 1),
first_order AS (
  SELECT buyer_id,
         date_trunc('month', min(order_date))::date AS month
  FROM clean_orders
  WHERE status = 'delivered'
  GROUP BY buyer_id),
bought AS (
  SELECT month, count(*) AS new_buyers
  FROM first_order
  GROUP BY month)
SELECT to_char(month, 'YYYY-MM') AS month,
       signups,
       new_buyers,
       signups - new_buyers AS never_bought_yet
FROM signed
JOIN bought USING (month)
WHERE month BETWEEN DATE '2025-08-01' AND DATE '2026-01-01'
ORDER BY month;

-- Create the view cohort_activity
CREATE VIEW cohort_activity AS
WITH monthly AS (
  SELECT o.buyer_id,
         date_trunc('month', o.order_date)::date AS active_month,
         count(DISTINCT o.order_id) AS orders,
         coalesce(sum(i.line_total), 0) AS revenue
  FROM clean_orders AS o
  LEFT JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY o.buyer_id, date_trunc('month', o.order_date)),
first_month AS (
  SELECT buyer_id, min(active_month) AS cohort
  FROM monthly
  GROUP BY buyer_id)
SELECT m.buyer_id,
       f.cohort,
       m.active_month,
       (extract(year FROM age(m.active_month, f.cohort)) * 12
        + extract(month FROM age(m.active_month, f.cohort)))::int AS month_index,
       m.orders,
       m.revenue
FROM monthly AS m
JOIN first_month AS f USING (buyer_id);

-- Group cohort_activity
SELECT month_index,
       count(*) AS active_buyers
FROM cohort_activity
WHERE cohort = DATE '2024-01-01'
  AND month_index <= 6
GROUP BY month_index
ORDER BY month_index;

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
CREATE VIEW cohort_activity AS
WITH monthly AS (
  SELECT o.buyer_id,
         date_trunc('month', o.order_date)::date AS active_month,
         count(DISTINCT o.order_id) AS orders,
         coalesce(sum(i.line_total), 0) AS revenue
  FROM clean_orders AS o
  LEFT JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY o.buyer_id, date_trunc('month', o.order_date)),
first_month AS (
  SELECT buyer_id, min(active_month) AS cohort
  FROM monthly
  GROUP BY buyer_id)
SELECT m.buyer_id,
       f.cohort,
       m.active_month,
       (extract(year FROM age(m.active_month, f.cohort)) * 12
        + extract(month FROM age(m.active_month, f.cohort)))::int AS month_index,
       m.orders,
       m.revenue
FROM monthly AS m
JOIN first_month AS f USING (buyer_id);

-- Join cohort_activity and sizes, A CTE
WITH sizes AS (
  SELECT cohort, count(*) AS buyers
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort)
SELECT to_char(c.cohort, 'YYYY-MM') AS cohort,
       s.buyers,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 1) / s.buyers, 1) AS m1,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 3) / s.buyers, 1) AS m3,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 6) / s.buyers, 1) AS m6,
       CASE WHEN c.cohort + interval '12 months' <= DATE '2026-06-01'
            THEN round(100.0 * count(*) FILTER (WHERE c.month_index = 12) / s.buyers, 1)
       END AS m12
FROM cohort_activity AS c
JOIN sizes AS s USING (cohort)
WHERE c.cohort BETWEEN DATE '2025-04-01' AND DATE '2025-09-01'
GROUP BY c.cohort, s.buyers
ORDER BY c.cohort;

-- CROSS JOIN of cohort_activity and sizes, A CTE
WITH sizes AS (
  SELECT cohort, count(*) AS buyers
  FROM cohort_activity
  WHERE month_index = 0
    AND cohort <= DATE '2025-06-01'
  GROUP BY cohort),
total AS (
  SELECT sum(buyers) AS all_buyers FROM sizes)
SELECT c.month_index,
       count(*) AS active_buyers,
       round(100.0 * count(*) / t.all_buyers, 1) AS retention_pct
FROM cohort_activity AS c
JOIN sizes USING (cohort)
CROSS JOIN total AS t
WHERE c.month_index <= 12
GROUP BY c.month_index, t.all_buyers
ORDER BY c.month_index;

-- Join cohort_activity and starters and buyers_clean, A CTE
WITH starters AS (
  SELECT buyer_id
  FROM cohort_activity
  WHERE month_index = 0
    AND cohort <= DATE '2025-06-01')
SELECT coalesce(b.acquisition_channel, '(unknown)') AS channel,
       count(DISTINCT s.buyer_id) AS buyers,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 1) / count(DISTINCT s.buyer_id), 1) AS m1,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 3) / count(DISTINCT s.buyer_id), 1) AS m3,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 6) / count(DISTINCT s.buyer_id), 1) AS m6,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 12) / count(DISTINCT s.buyer_id), 1) AS m12
FROM starters AS s
JOIN buyers_clean AS b USING (buyer_id)
JOIN cohort_activity AS c USING (buyer_id)
GROUP BY 1
ORDER BY m1 DESC;

-- Window function sum, A CTE
WITH monthly AS (
  SELECT date_trunc('quarter', cohort)::date AS quarter,
         month_index,
         count(*) AS active_buyers,
         sum(revenue) AS revenue
  FROM cohort_activity
  WHERE cohort BETWEEN DATE '2024-01-01' AND DATE '2025-06-01'
  GROUP BY 1, 2),
running AS (
  SELECT quarter, month_index, active_buyers,
         sum(revenue) OVER (PARTITION BY quarter ORDER BY month_index) AS cumulative
  FROM monthly)
SELECT to_char(quarter, 'YYYY-"Q"Q') AS cohort_quarter,
       max(active_buyers) FILTER (WHERE month_index = 0) AS buyers,
       round(max(cumulative) FILTER (WHERE month_index = 0) / max(active_buyers) FILTER (WHERE month_index = 0)) AS at_start,
       round(max(cumulative) FILTER (WHERE month_index = 3) / max(active_buyers) FILTER (WHERE month_index = 0)) AS after_3,
       round(max(cumulative) FILTER (WHERE month_index = 6) / max(active_buyers) FILTER (WHERE month_index = 0)) AS after_6,
       round(max(cumulative) FILTER (WHERE month_index = 12) / max(active_buyers) FILTER (WHERE month_index = 0)) AS after_12
FROM running
GROUP BY quarter
ORDER BY quarter;

-- A subquery on clean_orders
SELECT count(*) AS buyers,
       count(*) FILTER (WHERE orders >= 2) AS repeat_buyers,
       round(100.0 * count(*) FILTER (WHERE orders >= 2) / count(*), 1) AS repeat_pct,
       max(orders) AS most_orders
FROM (
  SELECT buyer_id, count(*) AS orders
  FROM clean_orders
  WHERE status = 'delivered'
  GROUP BY buyer_id) AS per_buyer;

-- Window function row_number, A CTE
WITH o AS (
  SELECT status,
         order_date,
         row_number() OVER (PARTITION BY buyer_id ORDER BY order_date, order_id) AS n,
         max(order_date) FILTER (WHERE status = 'delivered')
           OVER (PARTITION BY buyer_id) AS last_delivered
  FROM clean_orders)
SELECT status AS first_order_status,
       count(*) AS buyers,
       count(*) FILTER (WHERE last_delivered > order_date) AS bought_again,
       round(100.0 * count(*) FILTER (WHERE last_delivered > order_date) / count(*), 1) AS repeat_pct
FROM o
WHERE n = 1
  AND order_date < DATE '2025-12-31'
GROUP BY status
ORDER BY status;

-- Window function lag, row_number, A CTE
WITH o AS (
  SELECT order_date::date - lag(order_date::date) OVER w AS gap_days,
         row_number() OVER w AS n
  FROM clean_orders
  WHERE status = 'delivered'
  WINDOW w AS (PARTITION BY buyer_id ORDER BY order_date, order_id))
SELECT CASE WHEN n >= 4 THEN '4th or later' WHEN n = 3 THEN '3rd' ELSE '2nd' END AS order_number,
       count(*) AS orders,
       percentile_cont(0.25) WITHIN GROUP (ORDER BY gap_days) AS p25,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY gap_days) AS median,
       percentile_cont(0.75) WITHIN GROUP (ORDER BY gap_days) AS p75
FROM o
WHERE n >= 2
GROUP BY 1
ORDER BY 1;

-- Join cohort_activity and sizes, A CTE
WITH sizes AS (
  SELECT cohort, count(*) AS buyers
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort)
SELECT to_char(c.cohort, 'YYYY-MM') AS cohort,
       s.buyers,
       round(100.0 * count(*) FILTER (WHERE c.month_index = 6) / s.buyers, 1) AS m6_naive,
       CASE WHEN c.cohort + interval '6 months' <= DATE '2026-06-01'
            THEN round(100.0 * count(*) FILTER (WHERE c.month_index = 6) / s.buyers, 1)
       END AS m6
FROM cohort_activity AS c
JOIN sizes AS s USING (cohort)
WHERE c.cohort BETWEEN DATE '2025-11-01' AND DATE '2026-04-01'
GROUP BY c.cohort, s.buyers
ORDER BY c.cohort;

-- Join cohort_activity and sizes and r, A CTE
WITH sizes AS (
  SELECT cohort, count(*) AS buyers
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort),
r AS (
  SELECT c.cohort, s.buyers,
         count(*) FILTER (WHERE c.month_index = 1)::numeric / s.buyers AS p
  FROM cohort_activity AS c
  JOIN sizes AS s USING (cohort)
  GROUP BY c.cohort, s.buyers)
SELECT to_char(cohort, 'YYYY-MM') AS cohort,
       buyers,
       round(100 * p, 1) AS m1_pct,
       round(196 * sqrt(p * (1 - p) / buyers), 1) AS plus_minus,
       round(100 * p - 196 * sqrt(p * (1 - p) / buyers), 1) AS low,
       round(100 * p + 196 * sqrt(p * (1 - p) / buyers), 1) AS high
FROM r
WHERE cohort IN (DATE '2024-01-01', DATE '2024-02-01', DATE '2025-05-01', DATE '2025-11-01')
ORDER BY cohort;
