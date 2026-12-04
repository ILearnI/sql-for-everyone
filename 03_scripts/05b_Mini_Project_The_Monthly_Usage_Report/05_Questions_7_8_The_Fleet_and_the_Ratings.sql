-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: Questions 7-8: The Fleet and the Ratings
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-7-8-the-fleet-and-the-ratings/

-- Query bikes
SELECT COUNT(*) AS bikes
FROM bikes;

-- Group bikes
SELECT model, status, COUNT(*) AS bikes
FROM bikes
GROUP BY model, status
ORDER BY model, status;

-- Query bikes
SELECT COUNT(*) AS bikes,
       COUNT(*) FILTER (WHERE last_service IS NULL) AS never_serviced,
       COUNT(*) FILTER (WHERE model = 'electric') AS electric
FROM bikes;

-- Query trips
SELECT COUNT(*) AS trips, COUNT(rating) AS rated
FROM trips;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(rating) AS rated,
       ROUND(AVG(rating), 2) AS avg_rating
FROM trips
GROUP BY 1
ORDER BY 1;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(rating) AS rated,
       ROUND(AVG(rating), 2) AS avg_rating
FROM trips
GROUP BY 1
HAVING AVG(rating) < 3.9
ORDER BY 1;
