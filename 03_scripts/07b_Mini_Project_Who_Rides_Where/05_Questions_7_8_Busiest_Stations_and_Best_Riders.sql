-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: Questions 7-8: Busiest Stations and Best Riders
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-7-8-busiest-stations-and-best-riders/

-- Group trips
SELECT start_station_id, COUNT(*) AS trips
FROM trips
GROUP BY start_station_id
ORDER BY trips DESC
LIMIT 3;

-- Join trips and stations
SELECT s.name, s.district, COUNT(*) AS trips
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
GROUP BY s.district, s.name
ORDER BY trips DESC
LIMIT 5;

-- Join trips and riders
SELECT r.first_name, r.last_name,
       COUNT(*) AS trips,
       ROUND(SUM(t.fare), 2) AS fare
FROM trips t
JOIN riders r ON r.rider_id = t.rider_id
GROUP BY r.rider_id, r.first_name, r.last_name
HAVING COUNT(*) >= 19
ORDER BY trips DESC, fare DESC, r.rider_id;

-- Join stations and trips
SELECT s.station_id, s.name, s.capacity, t.trip_id
FROM stations s
JOIN trips t ON t.start_station_id = s.station_id
WHERE s.station_id = 13
ORDER BY t.trip_id
LIMIT 3;

-- Join stations and trips
SELECT s.district, SUM(s.capacity) AS docks
FROM stations s
JOIN trips t ON t.start_station_id = s.station_id
GROUP BY s.district
ORDER BY docks DESC;

-- Group stations
SELECT district, SUM(capacity) AS docks
FROM stations
GROUP BY district
ORDER BY docks DESC;
