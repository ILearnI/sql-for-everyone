-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: Delays and Outliers
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-delays-and-outliers/

-- Query flights
SELECT round(avg(arrival_delay_min), 2) AS average,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY arrival_delay_min) AS median,
       percentile_cont(0.9) WITHIN GROUP (ORDER BY arrival_delay_min) AS p90,
       percentile_cont(0.99) WITHIN GROUP (ORDER BY arrival_delay_min) AS p99
FROM flights;

-- Group flights
SELECT CASE WHEN arrival_delay_min < 0 THEN '1 early'
            WHEN arrival_delay_min <= 15 THEN '2 on time'
            WHEN arrival_delay_min <= 60 THEN '3 late'
            WHEN arrival_delay_min <= 180 THEN '4 very late'
            ELSE '5 over 3 hours' END AS bucket,
       count(*) AS flights
FROM flights
WHERE arrival_delay_min IS NOT NULL
GROUP BY 1
ORDER BY 1;

-- Group flights
SELECT width_bucket(arrival_delay_min, 0, 180, 12) AS bucket,
       count(*) AS flights
FROM flights
WHERE arrival_delay_min IS NOT NULL
GROUP BY 1
ORDER BY 1;

-- Query flights
SELECT flight_id, flight_number, departure_delay_min, arrival_delay_min
FROM flights
WHERE arrival_delay_min >= 600
ORDER BY arrival_delay_min DESC;

-- Query flights
SELECT round(avg(arrival_delay_min), 2) AS average_all,
       round(avg(arrival_delay_min) FILTER (WHERE arrival_delay_min < 600), 2) AS average_clean,
       count(*) FILTER (WHERE arrival_delay_min < 0) AS early
FROM flights;

-- Group scheduled_departure
SELECT extract(hour FROM scheduled_departure) AS hour,
       count(*) AS flights,
       round(avg(departure_delay_min), 1) AS avg_dep_delay
FROM flights
GROUP BY 1
ORDER BY 1;
