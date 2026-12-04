-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Operations Manager's First Questions
-- Lesson: Questions 3-4: Longest Trips and Free Quick Rides
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-3-4-longest-trips-and-free-quick-rides/

-- Query trips
SELECT trip_id, distance_km, duration_min
FROM trips
ORDER BY distance_km DESC
LIMIT 5;

-- Query trips
SELECT trip_id, distance_km,
       distance_km * 1000 AS metres
FROM trips
WHERE distance_km IS NOT NULL
ORDER BY distance_km DESC
LIMIT 5;

-- Query trips
SELECT trip_id, duration_min
FROM trips
WHERE duration_min IS NOT NULL
ORDER BY duration_min DESC
LIMIT 3;

-- Query trips
SELECT trip_id, duration_min, fare
FROM trips
WHERE duration_min BETWEEN 5 AND 10
LIMIT 5;

-- Query trips
SELECT trip_id, started_at, duration_min, fare
FROM trips
WHERE duration_min BETWEEN 5 AND 10
  AND fare = 0
ORDER BY started_at
LIMIT 10;

-- Query trips
SELECT DISTINCT duration_min
FROM trips
WHERE duration_min BETWEEN 9 AND 10
ORDER BY duration_min;
