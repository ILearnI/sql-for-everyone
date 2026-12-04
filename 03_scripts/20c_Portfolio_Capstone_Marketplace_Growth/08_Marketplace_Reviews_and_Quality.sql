-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Reviews and Quality
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-reviews-and-quality/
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

-- Group reviews
SELECT rating,
       count(*) AS reviews,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct
FROM reviews
GROUP BY rating
ORDER BY rating;

-- Query reviews
SELECT count(*) AS reviews,
       count(rating) AS rated,
       round(avg(rating), 2) AS avg_rating,
       round(avg(coalesce(rating, 0)), 2) AS avg_null_as_zero,
       round(100.0 * count(review_text) / count(*), 1) AS with_text_pct
FROM reviews;

-- Join reviews and clean_products
SELECT p.category_name,
       count(r.rating) AS ratings,
       round(avg(r.rating), 2) AS avg_rating
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
GROUP BY p.category_name
ORDER BY avg_rating DESC
LIMIT 5;

-- Join reviews and clean_products
SELECT p.category_name,
       count(r.rating) AS ratings,
       round(avg(r.rating), 2) AS avg_rating
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
GROUP BY p.category_name
HAVING count(r.rating) >= 100
ORDER BY avg_rating
LIMIT 5;

-- Window function rank, Join reviews and products and s
WITH s AS (
  SELECT p.seller_id,
         count(r.rating) AS ratings,
         avg(r.rating) AS avg_rating
  FROM reviews AS r
  JOIN products AS p USING (product_id)
  GROUP BY p.seller_id),
w AS (
  SELECT *,
         (ratings * avg_rating + 20 * (SELECT avg(rating) FROM reviews)) / (ratings + 20) AS weighted
  FROM s)
SELECT seller_id,
       ratings,
       round(avg_rating, 2) AS avg_rating,
       rank() OVER (ORDER BY avg_rating DESC) AS raw_rank,
       round(weighted, 2) AS weighted,
       rank() OVER (ORDER BY weighted DESC) AS weighted_rank
FROM w
ORDER BY raw_rank
LIMIT 6;

-- Join orders and order_items and reviews, A query with EXISTS
WITH x AS (
  SELECT r.*,
         p.seller_id,
         EXISTS (SELECT 1
                 FROM orders AS o
                 JOIN order_items AS oi USING (order_id)
                 WHERE o.buyer_id = r.buyer_id
                   AND oi.product_id = r.product_id
                   AND o.status <> 'cancelled') AS verified
  FROM reviews AS r
  JOIN products AS p USING (product_id))
SELECT verified,
       count(*) AS reviews,
       round(avg(rating), 2) AS avg_rating,
       round(100.0 * count(*) FILTER (WHERE rating = 5) / count(rating), 1) AS five_star_pct
FROM x
GROUP BY verified
ORDER BY verified;

-- Join orders and order_items and reviews, A query with EXISTS
WITH x AS (
  SELECT r.*,
         p.seller_id,
         EXISTS (SELECT 1
                 FROM orders AS o
                 JOIN order_items AS oi USING (order_id)
                 WHERE o.buyer_id = r.buyer_id
                   AND oi.product_id = r.product_id
                   AND o.status <> 'cancelled') AS verified
  FROM reviews AS r
  JOIN products AS p USING (product_id))
SELECT s.seller_name,
       count(*) AS reviews,
       count(*) FILTER (WHERE NOT x.verified) AS unverified,
       round(100.0 * count(*) FILTER (WHERE NOT x.verified) / count(*), 1) AS unverified_pct
FROM x
JOIN sellers AS s USING (seller_id)
GROUP BY s.seller_name
ORDER BY unverified DESC
LIMIT 4;

-- Join reviews and products
SELECT to_char(date_trunc('month', r.created_at), 'YYYY-MM') AS month,
       count(*) AS all_reviews,
       count(*) FILTER (WHERE p.seller_id = 65) AS seller_65,
       count(*) FILTER (WHERE p.seller_id <> 65) AS everyone_else
FROM reviews AS r
JOIN products AS p USING (product_id)
WHERE r.created_at >= '2025-06-01' AND r.created_at < '2025-12-01'
GROUP BY 1
ORDER BY 1;

-- Join reviews and buyers and products, A query with NOT EXISTS
SELECT split_part(lower(b.email), '@', 2) AS domain,
       count(DISTINCT r.buyer_id) AS accounts,
       min(b.signup_date) AS first_signup,
       max(b.signup_date) AS last_signup,
       max(r.created_at)::date AS last_review,
       count(*) AS reviews,
       count(*) FILTER (WHERE r.rating = 5) AS five_star
FROM reviews AS r
JOIN buyers AS b USING (buyer_id)
JOIN products AS p USING (product_id)
WHERE p.seller_id = 65
  AND NOT EXISTS (SELECT 1
                  FROM orders AS o
                  JOIN order_items AS oi USING (order_id)
                  WHERE o.buyer_id = r.buyer_id
                    AND oi.product_id = r.product_id
                    AND o.status <> 'cancelled')
GROUP BY 1
ORDER BY reviews DESC;

-- Join reviews and buyers
SELECT lower(b.email) LIKE '%@mailbox.net' AS ring_domain,
       count(*) AS reviews,
       round(100.0 * count(r.review_text) / count(*), 1) AS with_text_pct,
       count(DISTINCT r.review_text) AS distinct_texts,
       round(count(r.review_text) / count(DISTINCT r.review_text)::numeric, 1) AS uses_per_text
FROM reviews AS r
JOIN buyers AS b USING (buyer_id)
GROUP BY 1
ORDER BY 1;

-- Window function rank, Join orders and order_items and reviews
WITH x AS (
  SELECT r.*,
         p.seller_id,
         EXISTS (SELECT 1
                 FROM orders AS o
                 JOIN order_items AS oi USING (order_id)
                 WHERE o.buyer_id = r.buyer_id
                   AND oi.product_id = r.product_id
                   AND o.status <> 'cancelled') AS verified
  FROM reviews AS r
  JOIN products AS p USING (product_id)),
s AS (
  SELECT seller_id,
         count(rating) AS ratings,
         round(avg(rating), 2) AS avg_all,
         round(avg(rating) FILTER (WHERE verified), 2) AS avg_verified
  FROM x
  GROUP BY seller_id
  HAVING count(rating) >= 100)
SELECT s.seller_id, sl.seller_name, s.ratings, s.avg_all, s.avg_verified,
       rank() OVER (ORDER BY s.avg_all DESC) AS rank_before,
       rank() OVER (ORDER BY s.avg_verified DESC) AS rank_after
FROM s
JOIN sellers AS sl USING (seller_id)
ORDER BY rank_before
LIMIT 8;

-- Join reviews and order_items and orders, A CTE
WITH pr AS (
  SELECT product_id, avg(rating) AS avg_rating
  FROM reviews
  GROUP BY product_id
  HAVING count(rating) >= 20),
sold AS (
  SELECT oi.product_id,
         count(*) AS lines,
         count(*) FILTER (WHERE o.status = 'returned') AS returned
  FROM order_items AS oi
  JOIN orders AS o USING (order_id)
  WHERE o.status <> 'cancelled'
  GROUP BY oi.product_id)
SELECT CASE WHEN avg_rating < 3.5 THEN 'under 3.5'
            WHEN avg_rating < 4 THEN '3.5 to 3.99'
            WHEN avg_rating < 4.3 THEN '4.0 to 4.29'
            ELSE '4.3 and up' END AS rating_band,
       count(*) AS products,
       round(100.0 * sum(returned) / sum(lines), 1) AS return_pct
FROM pr
JOIN sold USING (product_id)
GROUP BY 1
ORDER BY min(avg_rating);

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
DROP VIEW IF EXISTS v_review_quality;

-- Create the view v_review_quality
CREATE VIEW v_review_quality AS
SELECT r.review_id, r.product_id, p.seller_id, p.category_name,
       r.buyer_id, r.rating,
       r.review_text IS NOT NULL AS has_text,
       r.created_at::date AS review_date,
       split_part(lower(b.email), '@', 2) AS email_domain,
       EXISTS (SELECT 1
         FROM orders AS o
         JOIN order_items AS oi USING (order_id)
         WHERE o.buyer_id = r.buyer_id
           AND oi.product_id = r.product_id
           AND o.status <> 'cancelled') AS verified
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
JOIN buyers AS b USING (buyer_id);
