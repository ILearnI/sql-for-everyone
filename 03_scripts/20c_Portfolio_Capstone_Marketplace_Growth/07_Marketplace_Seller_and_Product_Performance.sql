-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Seller and Product Performance
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-seller-and-product-performance/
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

-- Join sellers and clean_products and clean_order_items
SELECT s.seller_name,
       count(DISTINCT p.product_id) AS products,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(100.0 * sum(i.line_total) / sum(sum(i.line_total)) OVER (), 1) AS share_pct,
       round(sum(i.line_total) / count(DISTINCT p.product_id)) AS per_product
FROM sellers AS s
JOIN clean_products AS p USING (seller_id)
JOIN clean_order_items AS i USING (product_id)
JOIN clean_orders AS o USING (order_id)
WHERE o.status = 'delivered'
GROUP BY s.seller_id, s.seller_name
ORDER BY revenue DESC
LIMIT 10;

-- Join clean_orders and clean_order_items
SELECT count(*) AS joined_rows,
       count(DISTINCT o.order_id) AS real_orders,
       round(sum(o.shipping_fee)) AS shipping_wrong,
       (SELECT round(sum(shipping_fee)) FROM clean_orders
        WHERE status = 'delivered'
          AND order_id IN (SELECT order_id FROM clean_order_items)) AS shipping_right
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered';

-- Window function row_number, rank, dense_rank, Join clean_products and clean_order_items and clean_orders
WITH s AS (
  SELECT p.seller_id, count(DISTINCT o.order_id) AS orders
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
r AS (
  SELECT seller_id, orders,
         row_number() OVER (ORDER BY orders DESC, seller_id) AS row_no,
         rank() OVER (ORDER BY orders DESC) AS rnk,
         dense_rank() OVER (ORDER BY orders DESC) AS dense
  FROM s)
SELECT k.seller_name, r.orders, r.row_no, r.rnk, r.dense
FROM r
JOIN sellers AS k USING (seller_id)
WHERE r.row_no BETWEEN 18 AND 24
ORDER BY r.row_no;

-- Window function row_number, sum, Join clean_products and clean_order_items and clean_orders
WITH s AS (
  SELECT p.seller_id, sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
r AS (
  SELECT revenue,
         row_number() OVER (ORDER BY revenue DESC) AS rk,
         sum(revenue) OVER (ORDER BY revenue DESC) AS running,
         sum(revenue) OVER () AS total
  FROM s)
SELECT rk, round(revenue) AS revenue,
       round(100.0 * running / total, 1) AS cum_pct
FROM r
WHERE rk IN (1, 3, 5, 10, 20, 30, 50, 75, 100, 150)
ORDER BY rk;

-- Window function row_number, sum, Join clean_products and clean_order_items and clean_orders
WITH s AS (
  SELECT p.seller_id, sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
r AS (
  SELECT row_number() OVER (ORDER BY revenue DESC) AS rk,
         100.0 * sum(revenue) OVER (ORDER BY revenue DESC) / sum(revenue) OVER () AS cum_pct
  FROM s)
SELECT min(rk) FILTER (WHERE cum_pct >= 50) AS for_half,
       min(rk) FILTER (WHERE cum_pct >= 80) AS for_80,
       min(rk) FILTER (WHERE cum_pct >= 90) AS for_90,
       round(100 - max(cum_pct) FILTER (WHERE rk = 75), 1) AS small_half_pct
FROM r;

-- Window function lag, Join clean_products and clean_order_items and clean_orders
WITH m AS (
  SELECT p.seller_id,
         date_trunc('month', o.order_date)::date AS month,
         sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id, 2),
g AS (
  SELECT seller_id, month, revenue,
         lag(revenue) OVER (PARTITION BY seller_id ORDER BY month) AS prev
  FROM m)
SELECT k.seller_name, to_char(g.month, 'YYYY-MM') AS month,
       round(g.revenue) AS revenue,
       round(100.0 * (g.revenue - g.prev) / g.prev, 1) AS mom_pct
FROM g
JOIN sellers AS k USING (seller_id)
WHERE g.seller_id IN (96, 70, 118) AND g.month >= '2026-03-01'
ORDER BY k.seller_name, g.month;

-- Join sellers and clean_products and clean_order_items
SELECT CASE WHEN s.joined_date < '2024-01-01' THEN 'joined in 2023'
            ELSE 'joined 2024 or later' END AS seller_group,
       count(DISTINCT s.seller_id) AS sellers,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT s.seller_id)) AS per_seller
FROM sellers AS s
JOIN clean_products AS p USING (seller_id)
JOIN clean_order_items AS i USING (product_id)
JOIN clean_orders AS o USING (order_id)
WHERE o.status = 'delivered'
  AND o.order_date >= '2026-01-01'
  AND s.status = 'active'
GROUP BY 1
ORDER BY 1;

-- Join clean_products and clean_order_items and clean_orders
SELECT p.category_name,
       count(DISTINCT p.product_id) AS products,
       round(avg(i.unit_price), 2) AS avg_price,
       sum(i.quantity) AS units,
       round(sum(i.line_total)) AS revenue,
       round(100.0 * sum(i.line_total) / sum(sum(i.line_total)) OVER (), 1) AS share_pct
FROM clean_products AS p
JOIN clean_order_items AS i USING (product_id)
JOIN clean_orders AS o USING (order_id)
WHERE o.status = 'delivered'
GROUP BY p.category_name
ORDER BY revenue DESC
LIMIT 6;

-- Window function row_number, Join clean_products and clean_order_items and clean_orders
WITH p AS (
  SELECT c.category_name, c.product_name, c.product_id,
         sum(i.line_total) AS revenue,
         row_number() OVER (PARTITION BY c.category_name
                            ORDER BY sum(i.line_total) DESC) AS rk
  FROM clean_products AS c
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY c.category_name, c.product_id, c.product_name)
SELECT category_name, product_name, round(revenue) AS revenue
FROM p
WHERE rk = 1
ORDER BY revenue DESC
LIMIT 5;

-- Window function row_number, sum, Join clean_order_items and clean_orders and sold
WITH sold AS (
  SELECT i.product_id, sum(i.line_total) AS revenue
  FROM clean_order_items AS i
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY i.product_id),
r AS (
  SELECT row_number() OVER (ORDER BY revenue DESC) AS rk,
         sum(revenue) OVER (ORDER BY revenue DESC) AS running,
         sum(revenue) OVER () AS total
  FROM sold)
SELECT (SELECT count(*) FROM products) AS products,
       count(*) AS sold,
       (SELECT count(*) FROM products) - count(*) AS never_sold,
       min(rk) FILTER (WHERE running >= 0.5 * total) AS for_half,
       min(rk) FILTER (WHERE running >= 0.8 * total) AS for_80
FROM r;

-- Join clean_products and clean_order_items and clean_orders, A CTE
WITH s AS (
  SELECT p.seller_id,
         count(DISTINCT o.order_id) AS orders,
         count(DISTINCT o.order_id) FILTER (WHERE o.status = 'returned') AS returned,
         count(DISTINCT o.order_id) FILTER (WHERE o.status = 'cancelled') AS cancelled
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  GROUP BY p.seller_id)
SELECT k.seller_name, s.orders,
       round(100.0 * s.returned / s.orders, 1) AS returned_pct,
       round(100.0 * s.cancelled / s.orders, 1) AS cancelled_pct
FROM s
JOIN sellers AS k USING (seller_id)
WHERE s.orders >= 500
ORDER BY returned_pct DESC
LIMIT 6;

-- Create the view v_seller_scorecard
CREATE VIEW v_seller_scorecard AS
WITH delivered AS (
  SELECT p.seller_id,
         count(DISTINCT o.order_id) AS orders,
         sum(i.quantity) AS units,
         sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
outcome AS (
  SELECT p.seller_id,
         round(100.0 * count(DISTINCT o.order_id) FILTER (WHERE o.status = 'returned')
               / count(DISTINCT o.order_id), 1) AS returned_pct
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  GROUP BY p.seller_id),
catalog AS (
  SELECT seller_id, count(*) AS products
  FROM clean_products
  GROUP BY seller_id)
SELECT s.seller_id, s.seller_name, s.country, s.joined_date, s.status,
       c.products, d.orders, d.units,
       round(d.revenue) AS revenue,
       rank() OVER (ORDER BY d.revenue DESC) AS revenue_rank,
       round(100.0 * d.revenue / sum(d.revenue) OVER (), 1) AS share_pct,
       round(100.0 * sum(d.revenue) OVER (ORDER BY d.revenue DESC)
             / sum(d.revenue) OVER (), 1) AS cumulative_pct,
       round(d.revenue * s.commission_rate) AS commission,
       r.returned_pct
FROM sellers AS s
JOIN catalog AS c USING (seller_id)
LEFT JOIN delivered AS d USING (seller_id)
LEFT JOIN outcome AS r USING (seller_id);

-- Query v_seller_scorecard
SELECT seller_name, joined_date, revenue_rank, revenue, share_pct, returned_pct
FROM v_seller_scorecard
WHERE status = 'closed'
ORDER BY revenue_rank;
