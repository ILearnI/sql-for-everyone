-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: The Baseline and EXPLAIN
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-the-baseline-and-explain/

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
\i /work/meters_generate_small.sql
VACUUM ANALYZE readings
SET max_parallel_workers_per_gather = 0

-- Show the query plan
EXPLAIN
SELECT * FROM readings
WHERE meter_id = 1460
  AND read_at >= '2025-06-01'
  AND read_at < '2025-07-01';

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM readings
WHERE meter_id = 1460
  AND read_at >= '2025-06-01'
  AND read_at < '2025-07-01';

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.city,
       date_trunc('month', r.read_at) AS month,
       round(sum(r.kwh), 1) AS kwh
FROM readings r
JOIN meters m USING (meter_id)
GROUP BY 1, 2
ORDER BY 1, 2;

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.meter_id,
  (SELECT max(r.read_at)
   FROM readings r
   WHERE r.meter_id = m.meter_id) AS last_read
FROM meters m
WHERE m.status = 'faulty'
  AND m.city = 'London';

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM readings
WHERE date_trunc('day', read_at) = '2025-07-04';
