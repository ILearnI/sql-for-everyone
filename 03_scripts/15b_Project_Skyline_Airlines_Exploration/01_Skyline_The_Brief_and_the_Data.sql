-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: The Brief and the Data
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-the-brief-and-the-data/

-- A subquery on airports
SELECT (SELECT count(*) FROM airports) AS airports,
       (SELECT count(*) FROM aircraft) AS aircraft,
       (SELECT count(*) FROM routes) AS routes,
       (SELECT count(*) FROM flights) AS flights;

-- Query flights
SELECT flight_id, flight_number, scheduled_departure, departure_delay_min, status
FROM flights
ORDER BY flight_id
LIMIT 5;

-- Query flights
SELECT min(scheduled_departure)::date AS first_day,
       max(scheduled_departure)::date AS last_day,
       count(DISTINCT scheduled_departure::date) AS days
FROM flights;
