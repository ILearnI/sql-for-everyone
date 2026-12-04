-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Revenue and Growth
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-revenue-and-growth/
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

-- Create the view monthly_revenue
CREATE VIEW monthly_revenue AS
SELECT date_trunc('month', o.order_date)::date AS month,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY 1;

-- Group month
SELECT extract(year FROM month)::int AS year,
       count(*) AS months,
       sum(orders) AS orders,
       sum(revenue) AS revenue,
       round(sum(revenue) / sum(orders), 2) AS avg_order
FROM monthly_revenue
GROUP BY 1
ORDER BY 1;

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
CREATE VIEW monthly_revenue AS
SELECT date_trunc('month', o.order_date)::date AS month,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY 1;

-- Window function lag, A CTE
WITH g AS (
  SELECT month, revenue,
         round(100.0 * (revenue - lag(revenue) OVER (ORDER BY month))
               / lag(revenue) OVER (ORDER BY month), 1) AS mom_pct,
         round(100.0 * (revenue - lag(revenue, 12) OVER (ORDER BY month))
               / lag(revenue, 12) OVER (ORDER BY month), 1) AS yoy_pct
  FROM monthly_revenue
)
SELECT to_char(month, 'YYYY-MM') AS month, revenue, mom_pct, yoy_pct
FROM g
WHERE month >= '2025-06-01'
ORDER BY month;

-- Window function sum, A CTE
WITH r AS (
  SELECT month, revenue,
         sum(revenue) OVER (PARTITION BY extract(year FROM month)
                            ORDER BY month) AS year_to_date,
         sum(revenue) OVER (ORDER BY month) AS all_time
  FROM monthly_revenue
)
SELECT to_char(month, 'YYYY-MM') AS month, revenue, year_to_date, all_time
FROM r
WHERE month >= '2025-01-01'
ORDER BY month;

-- Window function avg, A CTE
WITH a AS (
  SELECT month, revenue,
         round(avg(revenue) OVER (ORDER BY month
               ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)) AS moving_avg_3
  FROM monthly_revenue
)
SELECT to_char(month, 'YYYY-MM') AS month, revenue, moving_avg_3
FROM a
WHERE month >= '2025-06-01'
ORDER BY month;

-- Join clean_orders and clean_order_items and clean_products
SELECT p.department,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(100.0 * sum(i.line_total) / sum(sum(i.line_total)) OVER (), 1) AS share_pct
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
JOIN clean_products AS p USING (product_id)
WHERE o.status = 'delivered'
GROUP BY p.department
ORDER BY revenue DESC;

-- Join clean_orders and clean_order_items and clean_products, A CTE
WITH c AS (
  SELECT p.category_name,
         round(sum(i.line_total) FILTER (WHERE o.order_date >= '2025-01-01'
                                           AND o.order_date < '2025-07-01')) AS h1_2025,
         round(sum(i.line_total) FILTER (WHERE o.order_date >= '2026-01-01')) AS h1_2026
  FROM clean_orders AS o
  JOIN clean_order_items AS i USING (order_id)
  JOIN clean_products AS p USING (product_id)
  WHERE o.status = 'delivered'
  GROUP BY p.category_name
)
SELECT category_name, h1_2025, h1_2026,
       round(100.0 * (h1_2026 - h1_2025) / h1_2025, 1) AS growth_pct
FROM c
ORDER BY h1_2026 DESC
LIMIT 8;

-- Join clean_orders and clean_order_items
SELECT o.shipping_country AS country,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(100.0 * sum(i.line_total) / sum(sum(i.line_total)) OVER (), 1) AS share_pct,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.shipping_country
ORDER BY revenue DESC;

-- Join clean_orders and clean_order_items and daily, A CTE
WITH daily AS (
  SELECT o.order_date::date AS day,
         count(DISTINCT o.order_id) AS orders,
         sum(i.line_total) AS revenue
  FROM clean_orders AS o
  JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
    AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01'
  GROUP BY 1
)
SELECT CASE WHEN day = '2025-11-28' THEN 'Black Friday' ELSE 'other days' END AS kind,
       count(*) AS days,
       round(avg(orders)) AS orders_per_day,
       round(avg(revenue)) AS revenue_per_day,
       round(sum(revenue) / sum(orders), 2) AS avg_order,
       round(100.0 * sum(revenue) / sum(sum(revenue)) OVER (), 1) AS share_of_month
FROM daily
GROUP BY 1
ORDER BY 1;

-- Window function lag, Join clean_orders and clean_order_items and m
WITH m AS (
  SELECT date_trunc('month', o.order_date)::date AS month,
         round(sum(i.line_total)) AS revenue,
         round(coalesce(sum(i.line_total) FILTER (
               WHERE o.order_date::date IN ('2025-11-28', '2025-12-01')), 0)) AS promo_days
  FROM clean_orders AS o
  JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
    AND o.order_date >= '2025-09-01' AND o.order_date < '2026-02-01'
  GROUP BY 1
)
SELECT to_char(month, 'YYYY-MM') AS month, revenue, promo_days,
       revenue - promo_days AS without_promo,
       round(100.0 * (revenue - promo_days)
             / lag(revenue - promo_days) OVER (ORDER BY month) - 100, 1) AS mom_without
FROM m
ORDER BY month;

-- Join o and clean_orders and clean_order_items
SELECT extract(year FROM o.order_date)::int AS year,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total * s.commission_rate)) AS commission,
       round(100.0 * sum(i.line_total * s.commission_rate) / sum(i.line_total), 2) AS take_rate_pct
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
JOIN clean_products AS p USING (product_id)
JOIN sellers AS s USING (seller_id)
WHERE o.status = 'delivered'
GROUP BY 1
ORDER BY 1;
