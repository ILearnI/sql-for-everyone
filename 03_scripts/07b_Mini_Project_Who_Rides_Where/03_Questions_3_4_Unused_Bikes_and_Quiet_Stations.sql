-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: Questions 3-4: Unused Bikes and Quiet Stations
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-3-4-unused-bikes-and-quiet-stations/

-- LEFT JOIN of bikes and trips
SELECT b.bike_id, t.trip_id
FROM bikes b
LEFT JOIN trips t ON t.bike_id = b.bike_id
WHERE b.bike_id IN (12, 13)
ORDER BY b.bike_id, t.trip_id
LIMIT 4;

-- LEFT JOIN of bikes and trips
SELECT b.bike_id, b.model, b.status
FROM bikes b
LEFT JOIN trips t ON t.bike_id = b.bike_id
WHERE t.trip_id IS NULL
ORDER BY b.bike_id;

-- Join bikes and trips
SELECT COUNT(DISTINCT b.bike_id) AS bikes_with_trips
FROM bikes b
JOIN trips t ON t.bike_id = b.bike_id;

-- LEFT JOIN of stations and trips
SELECT s.name, t.trip_id
FROM stations s
LEFT JOIN trips t ON t.start_station_id = s.station_id
WHERE s.name = 'Windmill Road'
ORDER BY t.trip_id
LIMIT 3;

-- LEFT JOIN of stations and trips
SELECT s.name, COUNT(t.trip_id) AS trips
FROM stations s
LEFT JOIN trips t ON t.start_station_id = s.station_id
GROUP BY s.station_id, s.name
ORDER BY trips, s.name
LIMIT 3;

-- LEFT JOIN of stations and trips
SELECT s.name,
       COUNT(*) AS count_star,
       COUNT(t.trip_id) AS count_trips
FROM stations s
LEFT JOIN trips t ON t.start_station_id = s.station_id
  AND t.fare > 6
GROUP BY s.station_id, s.name
ORDER BY count_trips, s.name
LIMIT 3;
