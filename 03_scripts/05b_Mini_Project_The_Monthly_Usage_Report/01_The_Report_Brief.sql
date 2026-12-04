-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Monthly Usage Report
-- Lesson: The Report Brief
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/the-report-brief/

-- Query trips
SELECT trip_id, started_at, ended_at, duration_min, fare, rating
FROM trips
LIMIT 3;

-- Query riders
SELECT member_type, joined_date
FROM riders
LIMIT 3;

-- Query bikes
SELECT bike_id, model, status, last_service
FROM bikes
LIMIT 3;
