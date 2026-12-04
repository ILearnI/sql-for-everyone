-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: Rewriting the Query
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-rewriting-the-query/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
\i /work/meters_generate_small.sql
CREATE INDEX idx_readings_read_at ON readings (read_at)
VACUUM ANALYZE readings
SET max_parallel_workers_per_gather = 0

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM readings
WHERE date_trunc('day', read_at) = '2025-07-04';

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM readings
WHERE read_at >= '2025-07-04'
  AND read_at < '2025-07-05';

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
SELECT m.meter_id, max(r.read_at) AS last_read
FROM meters m
JOIN readings r ON r.meter_id = m.meter_id
WHERE m.status = 'faulty'
  AND m.city = 'London'
GROUP BY m.meter_id;

-- Create an index on readings
CREATE INDEX idx_readings_meter_read_at
  ON readings (meter_id, read_at);
