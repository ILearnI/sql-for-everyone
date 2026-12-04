-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: Composite and Partial Indexes
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-composite-and-partial-indexes/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
\i /work/meters_generate_small.sql
VACUUM ANALYZE readings
SET max_parallel_workers_per_gather = 0

-- Create an index on readings
CREATE INDEX idx_readings_meter_read_at
  ON readings (meter_id, read_at);

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM readings
WHERE meter_id = 1460
  AND read_at >= '2025-06-01'
  AND read_at < '2025-07-01';

-- Drop the index idx_readings_meter_read_at
DROP INDEX idx_readings_meter_read_at;
CREATE INDEX idx_readings_read_at_meter
  ON readings (read_at, meter_id);

-- Create an index on readings
CREATE INDEX idx_readings_flagged
  ON readings (meter_id)
  WHERE quality <> 'ok';

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT meter_id, count(*) AS bad
FROM readings
WHERE quality <> 'ok'
GROUP BY meter_id
ORDER BY bad DESC, meter_id
LIMIT 10;
