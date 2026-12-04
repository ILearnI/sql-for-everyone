-- SQL for Everyone: From Zero to Confident
-- Project: Skyline Airlines Exploration
-- Lesson: Skyline: Cancellations and Their Causes
-- Database: skyline (setup: 00_setup/skyline-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/skyline-cancellations-and-their-causes/

-- Query flights
SELECT count(*) AS flights,
       count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
       round(100.0 * count(*) FILTER (WHERE status = 'cancelled') / count(*), 2) AS cancel_pct
FROM flights;

-- Group scheduled_departure
SELECT extract(month FROM scheduled_departure) AS month,
       count(*) AS flights,
       count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
       round(100.0 * count(*) FILTER (WHERE status = 'cancelled') / count(*), 2) AS cancel_pct
FROM flights
GROUP BY 1
ORDER BY 1;

-- Group flights
SELECT cancel_reason,
       count(*) AS cancelled,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS share_pct
FROM flights
WHERE status = 'cancelled'
GROUP BY cancel_reason
ORDER BY cancelled DESC;

-- Group flights
SELECT scheduled_departure::date AS day,
       count(*) AS crew_cancels
FROM flights
WHERE cancel_reason = 'crew'
  AND extract(month FROM scheduled_departure) = 9
GROUP BY 1
ORDER BY 2 DESC, 1
LIMIT 5;

-- Join flights and routes
SELECT r.origin,
       count(*) AS flights,
       count(*) FILTER (WHERE f.status = 'cancelled') AS cancelled,
       round(100.0 * count(*) FILTER (WHERE f.status = 'cancelled')
             / count(*), 2) AS cancel_pct
FROM flights f
JOIN routes r USING (route_id)
GROUP BY r.origin
ORDER BY cancel_pct DESC
LIMIT 4;

-- Join flights and routes
SELECT r.origin,
       count(*) AS flights,
       count(*) FILTER (WHERE f.status = 'cancelled') AS cancelled,
       round(100.0 * count(*) FILTER (WHERE f.status = 'cancelled')
             / count(*), 2) AS cancel_pct
FROM flights f
JOIN routes r USING (route_id)
GROUP BY r.origin
HAVING count(*) >= 1000
ORDER BY cancel_pct DESC
LIMIT 5;
