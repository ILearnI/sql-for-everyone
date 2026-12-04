-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Operations Manager's First Questions
-- Lesson: Questions 1-2: Riverside Stations and Districts
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-1-2-riverside-stations-and-districts/

-- Query stations
SELECT name, district, capacity
FROM stations;

-- Query stations
SELECT name, capacity
FROM stations
WHERE district = 'Riverside'
ORDER BY capacity DESC;

-- Query stations
SELECT name, district, capacity
FROM stations
ORDER BY capacity DESC
LIMIT 3;

-- Query stations
SELECT district
FROM stations;

-- Query stations
SELECT DISTINCT district
FROM stations
ORDER BY district;

-- Query riders
SELECT DISTINCT member_type
FROM riders
ORDER BY member_type;
