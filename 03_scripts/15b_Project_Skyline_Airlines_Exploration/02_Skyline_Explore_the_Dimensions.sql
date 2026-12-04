-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: Explore the Dimensions
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-explore-the-dimensions/

-- Group airports
SELECT region, count(*) AS airports
FROM airports
GROUP BY region
ORDER BY airports DESC, region;

-- Group aircraft
SELECT model, seats, count(*) AS aircraft
FROM aircraft
GROUP BY model, seats
ORDER BY seats;

-- Group flights
SELECT status,
       count(*) AS flights,
       count(actual_departure) AS departed,
       count(cancel_reason) AS with_reason,
       count(passengers) AS with_passengers
FROM flights
GROUP BY status
ORDER BY flights DESC;

-- Query flights
SELECT min(scheduled_departure)::date AS first_day,
       max(scheduled_departure)::date AS last_day,
       count(DISTINCT scheduled_departure::date) AS days_with_flights
FROM flights;

-- Group flights
SELECT flight_number,
       scheduled_departure::date AS day,
       count(*) AS copies
FROM flights
GROUP BY flight_number, scheduled_departure::date
HAVING count(*) > 1;

-- LEFT JOIN of routes and flights, UNION ALL of two queries
SELECT 'route without flights' AS quirk,
       r.origin || '-' || r.destination AS detail
FROM routes r
LEFT JOIN flights f USING (route_id)
GROUP BY r.route_id, r.origin, r.destination
HAVING count(f.flight_id) = 0
UNION ALL
SELECT 'airport without routes', a.airport_code
FROM airports a
WHERE NOT EXISTS (SELECT 1 FROM routes r
                  WHERE r.origin = a.airport_code
                     OR r.destination = a.airport_code);
