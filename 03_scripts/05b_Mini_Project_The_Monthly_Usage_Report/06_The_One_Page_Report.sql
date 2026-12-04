-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: The One-Page Report
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/the-one-page-report/

-- Group started_at
SELECT EXTRACT(QUARTER FROM started_at) AS quarter,
       COUNT(*) AS trips,
       ROUND(SUM(fare), 2) AS revenue,
       ROUND(AVG(duration_min), 1) AS avg_minutes,
       ROUND(AVG(rating), 2) AS avg_rating
FROM trips
GROUP BY 1
ORDER BY 1;

-- Query trips
SELECT COUNT(*) FILTER (WHERE fare = 0) AS free_trips,
       COUNT(*) FILTER (WHERE fare > 0) AS paid_trips
FROM trips;

-- Query trips
SELECT COUNT(*) AS trips,
       COUNT(fare) AS with_fare,
       ROUND(SUM(fare), 2) AS revenue
FROM trips;
