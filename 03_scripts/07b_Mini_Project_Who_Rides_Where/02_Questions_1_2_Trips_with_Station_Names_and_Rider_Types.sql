-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: Questions 1-2: Trips with Station Names and Rider Types
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-1-2-trips-with-station-names-and-rider-types/

-- Query trips
SELECT trip_id, start_station_id, started_at
FROM trips
ORDER BY started_at
LIMIT 5;

-- Join trips and stations
SELECT t.trip_id, s.name AS start_station, t.started_at
FROM trips t
JOIN stations s ON s.station_id = t.start_station_id
ORDER BY t.started_at
LIMIT 5;

-- Join trips and stations
SELECT COUNT(*) AS joined_trips
FROM trips t
JOIN stations s ON s.station_id = t.end_station_id;

-- Query trips
SELECT trip_id, rider_id, fare
FROM trips
ORDER BY trip_id
LIMIT 5;

-- Join trips and riders
SELECT t.trip_id, t.rider_id, r.member_type, t.fare
FROM trips t
JOIN riders r ON r.rider_id = t.rider_id
ORDER BY t.trip_id
LIMIT 5;

-- Query trips
SELECT COUNT(*) AS rows_returned
FROM trips t, riders r;
