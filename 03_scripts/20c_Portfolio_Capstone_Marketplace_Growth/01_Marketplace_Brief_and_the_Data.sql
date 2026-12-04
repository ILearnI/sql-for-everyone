-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Brief and the Data
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-brief-and-the-data/

-- UNION ALL of two queries
SELECT 'sellers' AS table_name, count(*) AS row_count FROM sellers
UNION ALL SELECT 'categories', count(*) FROM categories
UNION ALL SELECT 'products', count(*) FROM products
UNION ALL SELECT 'buyers', count(*) FROM buyers
UNION ALL SELECT 'orders', count(*) FROM orders
UNION ALL SELECT 'order_items', count(*) FROM order_items
UNION ALL SELECT 'reviews', count(*) FROM reviews
UNION ALL SELECT 'site_events', count(*) FROM site_events;

-- Group orders
SELECT status,
       count(*) AS orders,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS share_pct
FROM orders
GROUP BY status
ORDER BY orders DESC;

-- UNION ALL of two queries
SELECT 'orders' AS what, min(order_date)::date AS first_day, max(order_date)::date AS last_day, count(*) AS total
FROM orders
UNION ALL SELECT 'signups', min(signup_date), max(signup_date), count(*)
FROM buyers;
