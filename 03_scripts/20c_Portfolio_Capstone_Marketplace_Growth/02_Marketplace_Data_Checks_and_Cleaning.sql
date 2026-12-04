-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Data Checks and Cleaning
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-data-checks-and-cleaning/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Join order_items and products and orders, UNION ALL of two queries
SELECT 'negative quantities' AS problem, count(*) AS found FROM order_items WHERE quantity < 0
UNION ALL SELECT 'huge quantities, 100 or more', count(*) FROM order_items WHERE quantity >= 100
UNION ALL SELECT 'items with price zero', count(*) FROM order_items WHERE unit_price = 0
UNION ALL SELECT 'products with price zero', count(*) FROM products WHERE price = 0
UNION ALL SELECT 'products priced over 1000', count(*) FROM products WHERE price > 1000
UNION ALL SELECT 'products without a category', count(*) FROM products WHERE category_id IS NULL
UNION ALL SELECT 'orders before the signup date', count(*) FROM orders o JOIN buyers b USING (buyer_id) WHERE o.order_date::date < b.signup_date
UNION ALL SELECT 'emails used by two accounts', count(*) FROM (SELECT lower(email) FROM buyers GROUP BY 1 HAVING count(*) > 1) AS d
UNION ALL SELECT 'buyers with a country to fix', count(*) FROM buyers WHERE country NOT IN ('US', 'GB', 'DE', 'FR', 'CA', 'AU', 'ES', 'IT', 'BR', 'NL', 'IN', 'SE', 'JP')
UNION ALL SELECT 'orders with a country to fix', count(*) FROM orders WHERE shipping_country NOT IN ('US', 'GB', 'DE', 'FR', 'CA', 'AU', 'ES', 'IT', 'BR', 'NL', 'IN', 'SE', 'JP')
UNION ALL SELECT 'buyers with no country', count(*) FROM buyers WHERE country IS NULL
ORDER BY 2 DESC;

-- Group buyers
SELECT country, count(*) AS buyers
FROM buyers
WHERE lower(btrim(country)) IN ('us', 'usa', 'u.s.', 'united states')
GROUP BY country
ORDER BY buyers DESC;

-- Create the view country_map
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

-- LEFT JOIN of buyers and country_map
SELECT count(*) AS buyers,
       count(DISTINCT b.country) AS raw_spellings,
       count(DISTINCT lower(btrim(b.country))) AS after_trim_lower,
       count(DISTINCT m.code) AS codes,
       count(*) FILTER (WHERE b.country IS NOT NULL AND m.code IS NULL) AS unmatched
FROM buyers AS b
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country));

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

-- Group buyers
SELECT lower(email) AS email,
       array_agg(buyer_id ORDER BY buyer_id) AS accounts,
       array_agg(signup_date ORDER BY buyer_id) AS signed_up,
       count(DISTINCT email) AS spellings
FROM buyers
GROUP BY lower(email)
HAVING count(*) > 1
ORDER BY spellings DESC, 1
LIMIT 5;

-- Create the view buyer_map
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;

-- Create the view buyers_clean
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

-- Create the view clean_orders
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

-- Create the view clean_order_items
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;

-- Create the view clean_products
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);

-- UNION ALL of two queries
SELECT 'order_items' AS object,
       (SELECT count(*) FROM order_items) AS before,
       (SELECT count(*) FROM clean_order_items) AS after
UNION ALL SELECT 'buyers', (SELECT count(*) FROM buyers), (SELECT count(*) FROM buyers_clean)
UNION ALL SELECT 'orders', (SELECT count(*) FROM orders), (SELECT count(*) FROM clean_orders)
UNION ALL SELECT 'buyer country spellings', (SELECT count(DISTINCT country) FROM buyers), (SELECT count(DISTINCT country) FROM buyers_clean)
UNION ALL SELECT 'order country spellings', (SELECT count(DISTINCT shipping_country) FROM orders), (SELECT count(DISTINCT shipping_country) FROM clean_orders);

-- Join clean_orders and clean_order_items
SELECT count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered';
