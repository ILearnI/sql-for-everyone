-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: Questions 3-4: Busy Hours and Busy Months
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-3-4-busy-hours-and-busy-months/

-- Query trips
SELECT COUNT(*) AS trips
FROM trips
WHERE EXTRACT(HOUR FROM started_at) = 17;

-- Group started_at
SELECT EXTRACT(HOUR FROM started_at) AS hour,
       COUNT(*) AS trips
FROM trips
GROUP BY 1
ORDER BY trips DESC
LIMIT 5;

-- Group started_at
SELECT EXTRACT(HOUR FROM started_at) AS hour,
       COUNT(*) AS trips
FROM trips
WHERE EXTRACT(HOUR FROM started_at) BETWEEN 7 AND 9
GROUP BY 1
ORDER BY 1;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(*) AS trips
FROM trips
GROUP BY 1
ORDER BY trips DESC;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(*) AS trips
FROM trips
GROUP BY 1
HAVING COUNT(*) > 600
ORDER BY 1;

-- Group started_at
SELECT EXTRACT(MONTH FROM started_at) AS month,
       COUNT(*) AS trips
FROM trips
WHERE EXTRACT(MONTH FROM started_at) BETWEEN 6 AND 8
GROUP BY 1
ORDER BY 1;
