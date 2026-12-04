-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: Questions 5-6: Three Tables at Once
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-5-6-three-tables-at-once/

-- Query trips
SELECT trip_id, start_station_id, end_station_id
FROM trips
ORDER BY trip_id
LIMIT 5;

-- Join trips and stations
SELECT t.trip_id,
       a.name AS start_station,
       b.name AS end_station
FROM trips t
JOIN stations a ON a.station_id = t.start_station_id
JOIN stations b ON b.station_id = t.end_station_id
ORDER BY t.trip_id
LIMIT 5;

-- Join trips and stations: fails on purpose
SELECT t.trip_id, stations.name
FROM trips t
JOIN stations ON stations.station_id = t.start_station_id
JOIN stations ON stations.station_id = t.end_station_id;

-- Join trips and stations
SELECT t.trip_id, s.district
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
ORDER BY t.trip_id
LIMIT 5;

-- Join trips and stations and riders
SELECT s.district,
       r.member_type,
       COUNT(*) AS trips
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
JOIN riders r ON r.rider_id = t.rider_id
GROUP BY s.district, r.member_type
ORDER BY s.district, r.member_type;

-- Join trips and stations and riders
SELECT s.district,
       r.member_type,
       COUNT(*) AS trips
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
JOIN riders r ON r.rider_id = s.station_id
GROUP BY s.district, r.member_type
ORDER BY s.district, r.member_type;
