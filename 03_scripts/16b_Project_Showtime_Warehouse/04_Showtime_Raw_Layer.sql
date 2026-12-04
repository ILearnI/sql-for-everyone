-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Raw Layer
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-raw-layer/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Query information_schema
SELECT table_schema, table_name
FROM information_schema.tables
WHERE table_schema IN ('crm', 'ticketing')
ORDER BY table_schema, table_name;

-- Create the schema raw
CREATE SCHEMA raw;
CREATE SCHEMA clean;
CREATE SCHEMA dw;

-- Create the table raw from a query
CREATE TABLE raw.customers AS
SELECT *, now() AS loaded_at
FROM crm.customers;

-- Create the table raw from a query
CREATE TABLE raw.venues  AS SELECT *, now() AS loaded_at FROM ticketing.venues;
CREATE TABLE raw.events  AS SELECT *, now() AS loaded_at FROM ticketing.events;
CREATE TABLE raw.orders  AS SELECT *, now() AS loaded_at FROM ticketing.orders;
CREATE TABLE raw.tickets AS SELECT *, now() AS loaded_at FROM ticketing.tickets;

-- Query raw
SELECT crm_id, full_name, city, signup_date, marketing_opt_in, loaded_at
FROM raw.customers
ORDER BY crm_id
LIMIT 4;

-- Create the table raw from a query
CREATE TABLE raw.load_log AS
SELECT 'customers' AS table_name, 'crm.customers' AS source,
       (SELECT count(*) FROM crm.customers) AS source_rows,
       (SELECT count(*) FROM raw.customers) AS raw_rows, now() AS checked_at
UNION ALL SELECT 'venues', 'ticketing.venues', (SELECT count(*) FROM ticketing.venues), (SELECT count(*) FROM raw.venues), now()
UNION ALL SELECT 'events', 'ticketing.events', (SELECT count(*) FROM ticketing.events), (SELECT count(*) FROM raw.events), now()
UNION ALL SELECT 'orders', 'ticketing.orders', (SELECT count(*) FROM ticketing.orders), (SELECT count(*) FROM raw.orders), now()
UNION ALL SELECT 'tickets', 'ticketing.tickets', (SELECT count(*) FROM ticketing.tickets), (SELECT count(*) FROM raw.tickets), now();

-- Query raw
SELECT table_name, source_rows, raw_rows, source_rows = raw_rows AS matches
FROM raw.load_log
ORDER BY raw_rows;

-- EXCEPT of two queries
SELECT (SELECT count(*) FROM (SELECT ticket_id, order_id, event_id, seat_category, price, quantity, discount_code FROM ticketing.tickets
                              EXCEPT
                              SELECT ticket_id, order_id, event_id, seat_category, price, quantity, discount_code FROM raw.tickets) a) AS missing_in_raw,
       (SELECT count(*) FROM (SELECT ticket_id, order_id, event_id, seat_category, price, quantity, discount_code FROM raw.tickets
                              EXCEPT
                              SELECT ticket_id, order_id, event_id, seat_category, price, quantity, discount_code FROM ticketing.tickets) b) AS extra_in_raw;

-- Query raw
SELECT count(DISTINCT city) AS city_spellings, count(DISTINCT country) AS country_spellings,
       count(*) FILTER (WHERE email = '') AS empty_emails, count(*) FILTER (WHERE email IS NULL) AS null_emails
FROM raw.customers;

-- A subquery on raw
SELECT sum(raw_rows) AS total_rows, (SELECT sum(quantity) FROM raw.tickets) AS seats
FROM raw.load_log;
