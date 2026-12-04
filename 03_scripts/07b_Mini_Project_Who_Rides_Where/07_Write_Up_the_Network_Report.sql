-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: Write Up the Network Report
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/write-up-the-network-report/

-- Join trips and stations
SELECT s.district,
       COUNT(*) AS trips,
       ROUND(SUM(t.fare), 2) AS revenue
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
GROUP BY s.district
ORDER BY trips DESC;
