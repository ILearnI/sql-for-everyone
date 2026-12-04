-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Design the Layers
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-design-the-layers/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- UNION ALL of two queries
SELECT 'crm.customers' AS source_table, count(*) AS rows FROM crm.customers
UNION ALL SELECT 'ticketing.venues', count(*) FROM ticketing.venues
UNION ALL SELECT 'ticketing.events', count(*) FROM ticketing.events
UNION ALL SELECT 'ticketing.orders', count(*) FROM ticketing.orders
UNION ALL SELECT 'ticketing.tickets', count(*) FROM ticketing.tickets;

-- Query information_schema
SELECT schema_name
FROM information_schema.schemata
WHERE schema_name IN ('crm', 'ticketing', 'raw', 'clean', 'dw')
ORDER BY schema_name;

-- Create the schema raw
CREATE SCHEMA raw;
CREATE SCHEMA clean;
CREATE SCHEMA dw;

-- A transaction: change, check, then ROLLBACK or COMMIT
BEGIN;

-- Create the table dw
CREATE TABLE dw.dim_customer (
  customer_key int PRIMARY KEY,
  full_name text NOT NULL,
  email text,
  city text,
  country text,
  first_signup_date date
);
CREATE TABLE dw.fact_ticket_sales (
  ticket_line_id int PRIMARY KEY,
  customer_key int NOT NULL REFERENCES dw.dim_customer,
  event_key int NOT NULL,
  order_date_key int NOT NULL,
  quantity int NOT NULL,
  unit_price numeric(8,2) NOT NULL,
  net_amount numeric(10,2) NOT NULL
);

-- Describe dw (psql command)
\d dw.fact_ticket_sales

-- A query without a table
ROLLBACK;

-- Query information_schema
SELECT count(*) AS tables_in_dw
FROM information_schema.tables
WHERE table_schema = 'dw';
