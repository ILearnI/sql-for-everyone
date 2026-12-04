-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Operations Manager's First Questions
-- Lesson: Questions 7-8: Park Stations and Unhappy Riders
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-7-8-park-stations-and-unhappy-riders/

-- Query stations
SELECT name, district
FROM stations
WHERE name LIKE '%park%';

-- Query stations
SELECT name, district
FROM stations
WHERE name LIKE '%Park%'
ORDER BY name;

-- Query stations
SELECT name
FROM stations
WHERE name ILIKE '%park%';

-- Query trips
SELECT trip_id, rider_id, started_at, rating
FROM trips
WHERE started_at >= '2025-07-01'
  AND started_at <  '2025-07-08';

-- Query trips
SELECT trip_id, rider_id, started_at, rating
FROM trips
WHERE started_at >= '2025-07-01'
  AND started_at <  '2025-07-08'
  AND rating IN (1, 2)
ORDER BY started_at DESC;

-- Query trips
SELECT trip_id, rating
FROM trips
WHERE started_at >= '2025-07-01'
  AND started_at <  '2025-07-08'
  AND rating <= 2
ORDER BY started_at DESC;
