-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: Brief and the Data
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-brief-and-the-data/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Query generate_series
SELECT g, 'meter ' || g AS label
FROM generate_series(1, 5) AS g;

-- Query generate_series
SELECT g,
       (ARRAY['London','Manchester','Leeds'])[1 + floor(random() * 2.999)::int] AS city,
       round((0.05 + random() * 0.5)::numeric, 3) AS kwh
FROM generate_series(1, 5) AS g;

-- Build the Meters data (runs the generator script)
\i /work/meters_generate_small.sql

-- UNION ALL of two queries
SELECT 'customers' AS table_name, count(*) AS row_count
FROM customers
UNION ALL SELECT 'meters', count(*) FROM meters
UNION ALL SELECT 'readings', count(*) FROM readings
UNION ALL SELECT 'alerts', count(*) FROM alerts;

-- List the indexes (psql command)
\di
