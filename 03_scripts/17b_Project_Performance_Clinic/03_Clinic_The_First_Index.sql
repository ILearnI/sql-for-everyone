-- SQL for Everyone: From Zero to Confident
-- Project: Performance Clinic
-- Lesson: Clinic: The First Index
-- Database: meters (setup: 00_setup/meters-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/clinic-the-first-index/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
\i /work/meters_generate_small.sql
VACUUM ANALYZE readings
SET max_parallel_workers_per_gather = 0

-- Show the query plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM readings
WHERE meter_id = 1460;

-- Create an index on readings
CREATE INDEX idx_readings_meter
ON readings (meter_id);

-- A query without a table
SELECT pg_size_pretty(pg_relation_size('readings')) AS table_size,
       pg_size_pretty(pg_relation_size('idx_readings_meter')) AS index_size;

-- Create an index on readings
CREATE INDEX idx_readings_read_at ON readings (read_at);
CREATE INDEX idx_readings_kwh ON readings (kwh DESC);
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM readings
ORDER BY kwh DESC LIMIT 10;

-- Create an index on readings
CREATE INDEX idx_readings_quality ON readings (quality);
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM readings
WHERE quality = 'ok';
