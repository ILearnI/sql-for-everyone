-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: The Network Report
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/the-network-report/

-- Join trips and stations
SELECT s.district,
       COUNT(*) AS trips,
       ROUND(SUM(t.fare), 2) AS revenue,
       ROUND(AVG(t.rating), 2) AS avg_rating
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
GROUP BY s.district
ORDER BY trips DESC;

-- Join trips and stations and riders
SELECT s.district,
       COUNT(*) FILTER (WHERE r.member_type = 'member') AS members,
       COUNT(*) FILTER (WHERE r.member_type = 'casual') AS casual,
       COUNT(*) FILTER (WHERE r.member_type = 'student') AS students
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
JOIN riders r ON r.rider_id = t.rider_id
GROUP BY s.district
ORDER BY s.district;

-- Join trips and stations
SELECT COUNT(*) AS trips,
       ROUND(SUM(t.fare), 2) AS revenue
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id;

-- Join trips and stations
SELECT COUNT(*) AS trips,
       ROUND(SUM(t.fare), 2) AS revenue
FROM trips t
JOIN stations s ON s.station_id = t.end_station_id;
