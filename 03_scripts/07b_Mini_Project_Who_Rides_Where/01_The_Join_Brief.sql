-- SQL for Everyone: From Zero to Confident
-- Mini-Project: Who Rides Where
-- Lesson: The Join Brief
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/the-join-brief/

-- Query trips
SELECT trip_id, bike_id, rider_id, start_station_id, end_station_id
FROM trips
LIMIT 3;

-- Query stations
SELECT station_id, name, district
FROM stations
LIMIT 3;

-- Query riders
SELECT rider_id, first_name, member_type
FROM riders
LIMIT 3;
