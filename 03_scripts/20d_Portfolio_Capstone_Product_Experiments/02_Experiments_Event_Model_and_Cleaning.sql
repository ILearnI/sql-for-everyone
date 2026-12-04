-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Event Model and Cleaning
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-event-model-and-cleaning/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- A subquery on events
SELECT count(*) AS duplicate_groups,
       sum(copies - 1) AS extra_rows
FROM (
  SELECT count(*) AS copies
  FROM events
  GROUP BY user_id, event_name, event_ts
  HAVING count(*) > 1
) AS d;

-- Window function row_number
SELECT event_id, event_name, event_ts,
       row_number() OVER (PARTITION BY user_id, event_name, event_ts
                          ORDER BY event_id) AS copy_no
FROM events
WHERE user_id = 10410
ORDER BY event_ts, event_id
LIMIT 6;

-- LEFT JOIN of events and users
SELECT count(*) FILTER (WHERE e.user_id IS NULL) AS no_user,
       count(*) FILTER (WHERE e.event_ts < '2000-01-01') AS epoch_zero,
       count(*) FILTER (WHERE e.event_ts >= '2026-05-15') AS far_future,
       count(*) FILTER (WHERE e.event_ts >= '2000-01-01'
                          AND e.event_ts < u.signup_ts) AS before_signup
FROM events AS e
LEFT JOIN users AS u USING (user_id);

-- Window function lag
SELECT count(*) AS events,
       count(*) FILTER (WHERE event_ts < prev_ts) AS arrived_late
FROM (
  SELECT event_ts,
         lag(event_ts) OVER (PARTITION BY user_id ORDER BY event_id) AS prev_ts
  FROM events
  WHERE user_id IS NOT NULL
) AS x;

-- LEFT JOIN of users and events
SELECT CASE WHEN u.email LIKE '%@habitly.com' THEN 'staff account' ELSE 'load test' END AS kind,
       count(DISTINCT u.user_id) AS users,
       count(e.event_id) AS events
FROM users AS u
LEFT JOIN events AS e USING (user_id)
WHERE u.email LIKE '%@habitly.com' OR u.email LIKE 'loadtest+%'
GROUP BY kind
ORDER BY users DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS clean_assignments; DROP TABLE IF EXISTS clean_events, clean_users;

-- Create the table clean_users from a query
CREATE TABLE clean_users AS
SELECT *
FROM users
WHERE email NOT LIKE '%@habitly.com'
  AND email NOT LIKE 'loadtest+%';

-- Create the table clean_events from a query
CREATE TABLE clean_events AS
SELECT DISTINCT ON (e.user_id, e.event_name, e.event_ts) e.*
FROM events AS e
JOIN clean_users AS u USING (user_id)
WHERE e.event_ts >= u.signup_ts
  AND e.event_ts < '2026-05-15'
ORDER BY e.user_id, e.event_name, e.event_ts, e.event_id;

-- Create an index on clean_events
CREATE INDEX clean_events_user_ts ON clean_events (user_id, event_ts);
CREATE VIEW clean_assignments AS
SELECT a.*
FROM experiment_assignments AS a
JOIN clean_users USING (user_id);

-- LEFT JOIN of events and users, UNION ALL of two queries
WITH j AS (
  SELECT e.user_id, e.event_name, e.event_ts,
         u.user_id IS NOT NULL AS known,
         COALESCE(u.email LIKE '%@habitly.com' OR u.email LIKE 'loadtest+%', false) AS internal,
         COALESCE(e.event_ts < u.signup_ts, false) OR e.event_ts >= '2026-05-15' AS bad_time
  FROM events AS e
  LEFT JOIN users AS u USING (user_id)
)
SELECT '1 raw events' AS step, count(*) AS rows_left FROM j
UNION ALL SELECT '2 with a user', count(*) FROM j WHERE known
UNION ALL SELECT '3 real users only', count(*) FROM j WHERE known AND NOT internal
UNION ALL SELECT '4 sane timestamps', count(*) FROM j WHERE known AND NOT internal AND NOT bad_time
UNION ALL SELECT '5 one copy each', count(*)
FROM (SELECT DISTINCT user_id, event_name, event_ts
      FROM j WHERE known AND NOT internal AND NOT bad_time) AS d;

-- UNION ALL of two queries
SELECT 'users' AS object,
       (SELECT count(*) FROM users) AS raw_rows,
       (SELECT count(*) FROM clean_users) AS clean_rows
UNION ALL
SELECT 'events', (SELECT count(*) FROM events), (SELECT count(*) FROM clean_events)
UNION ALL
SELECT 'assignments', (SELECT count(*) FROM experiment_assignments), (SELECT count(*) FROM clean_assignments);

-- Group clean_events
SELECT properties->>'app_version' AS app_version,
       count(*) AS events
FROM clean_events
GROUP BY app_version
ORDER BY app_version;
