-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Brief and Requirements
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-brief-and-requirements/

-- UNION ALL of two queries
SELECT 'customers' AS table_name, count(*) AS row_count FROM crm.customers
UNION ALL SELECT 'venues', count(*) FROM ticketing.venues
UNION ALL SELECT 'events', count(*) FROM ticketing.events
UNION ALL SELECT 'orders', count(*) FROM ticketing.orders
UNION ALL SELECT 'tickets', count(*) FROM ticketing.tickets;

-- Query crm
SELECT crm_id, full_name, email, city, country
FROM crm.customers
ORDER BY crm_id
LIMIT 5;

-- Query ticketing
SELECT order_id, customer_ref, channel, status
FROM ticketing.orders
ORDER BY order_id
LIMIT 5;
