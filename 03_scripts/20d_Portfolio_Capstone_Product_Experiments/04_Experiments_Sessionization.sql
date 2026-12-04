-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Sessionization
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-sessionization/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS sessions;
DROP VIEW IF EXISTS clean_assignments;
DROP TABLE IF EXISTS clean_events;
DROP TABLE IF EXISTS clean_users;
CREATE TABLE clean_users AS
SELECT *
FROM users
WHERE email NOT LIKE '%@habitly.com'
  AND email NOT LIKE 'loadtest+%';
CREATE TABLE clean_events AS
SELECT DISTINCT ON (e.user_id, e.event_name, e.event_ts) e.*
FROM events AS e
JOIN clean_users AS u USING (user_id)
WHERE e.event_ts >= u.signup_ts
  AND e.event_ts < '2026-05-15'
ORDER BY e.user_id, e.event_name, e.event_ts, e.event_id;
CREATE INDEX clean_events_user_ts ON clean_events (user_id, event_ts);
CREATE VIEW clean_assignments AS
SELECT a.*
FROM experiment_assignments AS a
JOIN clean_users USING (user_id);
ANALYZE clean_users;
ANALYZE clean_events;

-- Window function lag
SELECT event_name, event_ts,
       event_ts - lag(event_ts) OVER (PARTITION BY user_id
                                      ORDER BY event_ts, event_id) AS gap
FROM clean_events
WHERE user_id = 425
ORDER BY event_ts, event_id;

-- Window function lag, sum, A CTE
WITH flagged AS (
  SELECT user_id, event_id, event_name, event_ts,
         CASE WHEN lag(event_ts) OVER w IS NULL
                OR event_ts - lag(event_ts) OVER w > interval '30 minutes'
              THEN 1 ELSE 0 END AS new_session
  FROM clean_events
  WHERE user_id = 425
  WINDOW w AS (PARTITION BY user_id ORDER BY event_ts, event_id)
)
SELECT event_name, event_ts, new_session,
       sum(new_session) OVER (PARTITION BY user_id
                              ORDER BY event_ts, event_id) AS session_no
FROM flagged
ORDER BY event_ts, event_id;

-- Create the view sessions
CREATE VIEW sessions AS
WITH flagged AS (
  SELECT user_id, event_id, event_ts,
         CASE WHEN lag(event_ts) OVER w IS NULL
                OR event_ts - lag(event_ts) OVER w > interval '30 minutes'
              THEN 1 ELSE 0 END AS new_session
  FROM clean_events
  WINDOW w AS (PARTITION BY user_id ORDER BY event_ts, event_id)
),
numbered AS (
  SELECT *, sum(new_session) OVER (PARTITION BY user_id
                                   ORDER BY event_ts, event_id) AS session_no
  FROM flagged
)
SELECT user_id, session_no,
       min(event_ts) AS started,
       max(event_ts) AS ended,
       count(*) AS events,
       extract(epoch FROM max(event_ts) - min(event_ts)) AS seconds
FROM numbered
GROUP BY user_id, session_no;

-- Query sessions
SELECT count(*) AS sessions,
       count(DISTINCT user_id) AS people,
       round(count(*)::numeric / count(DISTINCT user_id), 2) AS per_person,
       round(avg(events), 2) AS avg_events,
       round(avg(seconds)) AS avg_seconds,
       max(events) AS most_events,
       max(seconds)::int AS longest_seconds
FROM sessions;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS sessions;
DROP VIEW IF EXISTS clean_assignments;
DROP TABLE IF EXISTS clean_events;
DROP TABLE IF EXISTS clean_users;
CREATE TABLE clean_users AS
SELECT *
FROM users
WHERE email NOT LIKE '%@habitly.com'
  AND email NOT LIKE 'loadtest+%';
CREATE TABLE clean_events AS
SELECT DISTINCT ON (e.user_id, e.event_name, e.event_ts) e.*
FROM events AS e
JOIN clean_users AS u USING (user_id)
WHERE e.event_ts >= u.signup_ts
  AND e.event_ts < '2026-05-15'
ORDER BY e.user_id, e.event_name, e.event_ts, e.event_id;
CREATE INDEX clean_events_user_ts ON clean_events (user_id, event_ts);
CREATE VIEW clean_assignments AS
SELECT a.*
FROM experiment_assignments AS a
JOIN clean_users USING (user_id);
ANALYZE clean_users;
ANALYZE clean_events;
CREATE VIEW sessions AS
WITH flagged AS (
  SELECT user_id, event_id, event_ts,
         CASE WHEN lag(event_ts) OVER w IS NULL
                OR event_ts - lag(event_ts) OVER w > interval '30 minutes'
              THEN 1 ELSE 0 END AS new_session
  FROM clean_events
  WINDOW w AS (PARTITION BY user_id ORDER BY event_ts, event_id)
),
numbered AS (
  SELECT *, sum(new_session) OVER (PARTITION BY user_id
                                   ORDER BY event_ts, event_id) AS session_no
  FROM flagged
)
SELECT user_id, session_no,
       min(event_ts) AS started,
       max(event_ts) AS ended,
       count(*) AS events,
       extract(epoch FROM max(event_ts) - min(event_ts)) AS seconds
FROM numbered
GROUP BY user_id, session_no;

-- Group sessions
SELECT events, count(*) AS sessions,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct
FROM sessions
GROUP BY events
ORDER BY events;

-- Query sessions
SELECT count(*) FILTER (WHERE events = 1) AS bounce,
       count(*) FILTER (WHERE events > 1 AND seconds < 60) AS under_1_min,
       count(*) FILTER (WHERE seconds >= 60 AND seconds < 300) AS one_to_5_min,
       count(*) FILTER (WHERE seconds >= 300) AS over_5_min,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY seconds) AS median_seconds
FROM sessions;

-- Group sessions
SELECT session_no = 1 AS first_session,
       count(*) AS sessions,
       round(100.0 * count(*) FILTER (WHERE events = 1) / count(*), 1) AS bounce_pct,
       round(avg(events), 2) AS avg_events,
       round(avg(seconds)) AS avg_seconds
FROM sessions
GROUP BY session_no = 1
ORDER BY first_session DESC;

-- Group sessions
SELECT date_trunc('week', started)::date AS week,
       count(*) AS sessions,
       count(DISTINCT user_id) AS people,
       round(count(*)::numeric / count(DISTINCT user_id), 2) AS per_person
FROM sessions
WHERE started >= '2026-02-02' AND started < '2026-03-30'
GROUP BY 1
ORDER BY 1;

-- Window function lag, A CTE
WITH gaps AS (
  SELECT event_ts - lag(event_ts) OVER (PARTITION BY user_id
                                        ORDER BY event_ts, event_id) AS gap
  FROM clean_events
)
SELECT count(*) FILTER (WHERE gap IS NULL OR gap > interval '1 minute') AS min_1,
       count(*) FILTER (WHERE gap IS NULL OR gap > interval '2 minutes') AS min_2,
       count(*) FILTER (WHERE gap IS NULL OR gap > interval '15 minutes') AS min_15,
       count(*) FILTER (WHERE gap IS NULL OR gap > interval '30 minutes') AS min_30,
       count(*) FILTER (WHERE gap IS NULL OR gap > interval '60 minutes') AS min_60,
       count(*) FILTER (WHERE gap IS NULL OR gap > interval '24 hours') AS hours_24
FROM gaps;

-- Group sessions
SELECT user_id,
       count(*) AS sessions,
       count(DISTINCT started::date) AS active_days,
       round(count(*)::numeric / count(DISTINCT started::date), 1) AS per_day,
       max(events) AS biggest
FROM sessions
GROUP BY user_id
ORDER BY sessions DESC
LIMIT 5;

-- Query sessions
SELECT user_id, started, events, seconds::int AS seconds
FROM sessions
ORDER BY events DESC, seconds DESC
LIMIT 5;

-- Join clean_events and sessions
SELECT d.day, d.people AS dau, s.sessions,
       round(s.sessions::numeric / d.people, 2) AS per_person
FROM (SELECT event_ts::date AS day, count(DISTINCT user_id) AS people
      FROM clean_events
      GROUP BY 1) AS d
JOIN (SELECT started::date AS day, count(*) AS sessions
      FROM sessions
      GROUP BY 1) AS s ON s.day = d.day
WHERE d.day IN ('2026-01-15', '2026-02-14', '2026-03-02', '2026-03-31', '2026-04-30')
ORDER BY d.day;

-- Group started
SELECT CASE WHEN extract(hour FROM started) < 6 THEN '00-05'
            WHEN extract(hour FROM started) < 12 THEN '06-11'
            WHEN extract(hour FROM started) < 18 THEN '12-17'
            ELSE '18-23' END AS utc_hours,
       count(*) AS sessions,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct
FROM sessions
GROUP BY 1
ORDER BY 1;
