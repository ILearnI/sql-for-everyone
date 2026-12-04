-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: Questions 5-6: Riders and Stations
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-5-6-riders-and-stations/

-- Query riders
SELECT COUNT(*) AS riders
FROM riders;

-- Group riders
SELECT member_type, COUNT(*) AS riders
FROM riders
GROUP BY member_type
ORDER BY riders DESC;

-- Group joined_date
SELECT EXTRACT(YEAR FROM joined_date) AS year, member_type, COUNT(*) AS riders
FROM riders
GROUP BY 1, 2
ORDER BY 1, 2;

-- Group stations
SELECT district, COUNT(*) AS stations
FROM stations
GROUP BY district
ORDER BY district;

-- Group stations
SELECT district, COUNT(*) AS stations,
       SUM(capacity) AS docks,
       ROUND(AVG(capacity), 1) AS avg_capacity
FROM stations
GROUP BY district
HAVING SUM(capacity) >= 90
ORDER BY docks DESC;

-- Group stations
SELECT district, COUNT(*) AS stations,
       SUM(capacity) AS docks,
       ROUND(AVG(capacity), 1) AS avg_capacity
FROM stations
GROUP BY district
HAVING SUM(capacity) > 100
ORDER BY docks DESC;
