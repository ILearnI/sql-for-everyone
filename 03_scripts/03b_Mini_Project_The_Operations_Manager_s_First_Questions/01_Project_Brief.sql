-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Operations Manager's First Questions
-- Lesson: Project Brief
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/operations-manager-project-brief/

-- Query stations
SELECT station_id, name, district, capacity
FROM stations
LIMIT 3;

-- Query trips
SELECT trip_id, bike_id, rider_id, started_at, ended_at, distance_km, fare
FROM trips
LIMIT 3;

-- Query riders
SELECT rider_id, first_name, last_name, email, member_type, joined_date
FROM riders
LIMIT 3;
