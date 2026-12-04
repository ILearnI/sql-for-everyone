-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: The Summary View
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-the-summary-view/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Create the view skyline_summary
CREATE VIEW skyline_summary AS
WITH real_flights AS (
  SELECT DISTINCT ON (flight_number, scheduled_departure) *
  FROM flights
  ORDER BY flight_number, scheduled_departure, flight_id
),
monthly AS (
  SELECT to_char(scheduled_departure, 'YYYY-MM') AS month,
         count(*) AS flights,
         round(100.0 * count(*) FILTER (WHERE status = 'cancelled') / count(*), 2) AS cancel_pct,
         round(avg(arrival_delay_min) FILTER (WHERE arrival_delay_min < 600), 1) AS avg_delay,
         percentile_cont(0.5) WITHIN GROUP (ORDER BY arrival_delay_min)
           FILTER (WHERE arrival_delay_min < 600) AS median_delay
  FROM real_flights
  GROUP BY 1
),
route_counts AS (
  SELECT to_char(f.scheduled_departure, 'YYYY-MM') AS month,
         r.origin || '-' || r.destination AS route,
         count(*) AS n
  FROM real_flights f JOIN routes r USING (route_id)
  GROUP BY 1, 2
),
busiest AS (
  SELECT DISTINCT ON (month) month, route AS busiest_route
  FROM route_counts
  ORDER BY month, n DESC, route
)
SELECT month, flights, cancel_pct, avg_delay, median_delay, busiest_route
FROM monthly JOIN busiest USING (month);

-- Query skyline_summary
SELECT *
FROM skyline_summary
ORDER BY month;

-- A subquery on flights
SELECT sum(flights) AS flights_in_view,
       (SELECT count(*) FROM flights) AS rows_in_table,
       (SELECT count(DISTINCT (flight_number, scheduled_departure)) FROM flights) AS real_flights
FROM skyline_summary;

-- Query skyline_summary
SELECT month, cancel_pct, busiest_route
FROM skyline_summary
ORDER BY cancel_pct DESC
LIMIT 3;
