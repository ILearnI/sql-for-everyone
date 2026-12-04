-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: Seasons and Weekdays
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-seasons-and-weekdays/

-- Group flights
SELECT date_trunc('month', scheduled_departure)::date AS month,
       count(*) AS flights
FROM flights
GROUP BY 1
ORDER BY 1;

-- Window function lag, A CTE
WITH monthly AS (
  SELECT date_trunc('month', scheduled_departure)::date AS month,
         count(*) AS flights
  FROM flights
  GROUP BY 1
)
SELECT month, flights,
       lag(flights) OVER (ORDER BY month) AS prev_month,
       round(100.0 * (flights - lag(flights) OVER (ORDER BY month))
             / lag(flights) OVER (ORDER BY month), 1) AS pct_change
FROM monthly
ORDER BY month;

-- Window function sum, avg, A CTE
WITH monthly AS (
  SELECT date_trunc('month', scheduled_departure)::date AS month,
         count(*) AS flights
  FROM flights
  GROUP BY 1
)
SELECT month, flights,
       sum(flights) OVER (ORDER BY month) AS running_total,
       round(avg(flights) OVER (ORDER BY month
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)) AS moving_avg_3
FROM monthly
ORDER BY month;

-- Group flights
SELECT to_char(scheduled_departure, 'Dy') AS weekday,
       count(*) AS flights,
       round(avg(arrival_delay_min), 1) AS avg_arrival_delay
FROM flights
GROUP BY extract(isodow FROM scheduled_departure), 1
ORDER BY extract(isodow FROM scheduled_departure);

-- Group scheduled_departure
SELECT extract(month FROM scheduled_departure) AS month,
       count(*) FILTER (WHERE extract(isodow FROM scheduled_departure) = 5) AS fri,
       count(*) FILTER (WHERE extract(isodow FROM scheduled_departure) = 7) AS sun,
       count(*) FILTER (WHERE extract(isodow FROM scheduled_departure) = 2) AS tue
FROM flights
GROUP BY 1
ORDER BY 1;

-- Group scheduled_departure
SELECT extract(hour FROM scheduled_departure) AS hour,
       count(*) AS flights,
       round(avg(departure_delay_min), 1) AS avg_dep_delay
FROM flights
GROUP BY 1
ORDER BY 1;
