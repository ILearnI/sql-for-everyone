-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: Routes and Airports
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-routes-and-airports/

-- Window function rank, Join flights and routes and per_airport
WITH per_airport AS (
  SELECT r.origin AS airport, count(*) AS departures
  FROM flights f
  JOIN routes r ON r.route_id = f.route_id
  GROUP BY r.origin
)
SELECT airport, departures,
       rank() OVER (ORDER BY departures DESC) AS rnk
FROM per_airport
ORDER BY rnk
LIMIT 5;

-- Window function row_number, rank, dense_rank, Join flights and routes and per_route
WITH per_route AS (
  SELECT r.origin || '-' || r.destination AS route,
         count(*) AS flights
  FROM flights f
  JOIN routes r ON r.route_id = f.route_id
  GROUP BY r.route_id, r.origin, r.destination
)
SELECT route, flights,
       row_number() OVER (ORDER BY flights DESC, route) AS row_no,
       rank() OVER (ORDER BY flights DESC) AS rnk,
       dense_rank() OVER (ORDER BY flights DESC) AS dense
FROM per_route
ORDER BY flights DESC, route
LIMIT 12;

-- Window function sum, Join flights and routes and per_airport
WITH per_airport AS (
  SELECT r.origin AS airport, count(*) AS departures
  FROM flights f
  JOIN routes r ON r.route_id = f.route_id
  GROUP BY r.origin
)
SELECT airport, departures,
       round(100.0 * departures / sum(departures) OVER (), 1) AS pct,
       round(100.0 * sum(departures) OVER (ORDER BY departures DESC, airport)
             / sum(departures) OVER (), 1) AS cumulative_pct
FROM per_airport
ORDER BY departures DESC
LIMIT 5;

-- Join flights and routes
SELECT r.origin || '-' || r.destination AS route,
       count(*) AS flights,
       round(avg(f.arrival_delay_min), 1) AS avg_delay
FROM flights f
JOIN routes r ON r.route_id = f.route_id
GROUP BY r.route_id, r.origin, r.destination
HAVING count(*) >= 100
ORDER BY avg_delay DESC
LIMIT 6;

-- Window function rank, Join flights and routes and airports
WITH per_airport AS (
  SELECT a.region, a.airport_code, count(*) AS departures
  FROM flights f
  JOIN routes r ON r.route_id = f.route_id
  JOIN airports a ON a.airport_code = r.origin
  GROUP BY a.region, a.airport_code
), ranked AS (
  SELECT region, airport_code, departures,
         rank() OVER (PARTITION BY region ORDER BY departures DESC) AS rnk
  FROM per_airport
)
SELECT region, airport_code, departures, rnk
FROM ranked
WHERE rnk <= 2
ORDER BY region, rnk;
