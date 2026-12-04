-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: The Before and After Report
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-the-before-and-after-report/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
\i /work/meters_generate_small.sql
CREATE INDEX idx_readings_meter_read_at ON readings (meter_id, read_at)
VACUUM ANALYZE readings
SET max_parallel_workers_per_gather = 0

-- Create the materialized view monthly_city_kwh
CREATE MATERIALIZED VIEW monthly_city_kwh AS
SELECT m.city,
       date_trunc('month', r.read_at) AS month,
       round(sum(r.kwh), 1) AS kwh
FROM readings r
JOIN meters m USING (meter_id)
GROUP BY 1, 2;

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM monthly_city_kwh
ORDER BY city, month;

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.meter_id,
  (SELECT max(r.read_at)
   FROM readings r
   WHERE r.meter_id = m.meter_id) AS last_read
FROM meters m
WHERE m.status = 'faulty'
  AND m.city = 'London';

-- Query pg_indexes
SELECT indexname,
       pg_size_pretty(pg_relation_size(indexname::regclass)) AS size
FROM pg_indexes
WHERE tablename = 'readings'
ORDER BY pg_relation_size(indexname::regclass) DESC;
