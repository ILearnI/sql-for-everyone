-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: Questions 1-2: Headline Numbers and Monthly Trips
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-1-2-headline-numbers-and-monthly-trips/

-- Query trips
SELECT COUNT(*) AS trips
FROM trips;

-- Query trips
SELECT COUNT(*) AS trips,
       COUNT(ended_at) AS finished,
       ROUND(SUM(fare), 2) AS revenue,
       ROUND(AVG(duration_min), 1) AS avg_minutes,
       MAX(distance_km) AS longest_km
FROM trips;

-- Query trips
SELECT COUNT(*) AS all_trips,
       COUNT(ended_at) AS with_end,
       COUNT(*) - COUNT(ended_at) AS unfinished
FROM trips;

-- Query started_at
SELECT EXTRACT(MONTH FROM started_at) AS month
FROM trips
LIMIT 5;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(*) AS trips
FROM trips
GROUP BY 1
ORDER BY 1;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(*) AS trips
FROM trips
GROUP BY 1
ORDER BY trips DESC
LIMIT 3;
