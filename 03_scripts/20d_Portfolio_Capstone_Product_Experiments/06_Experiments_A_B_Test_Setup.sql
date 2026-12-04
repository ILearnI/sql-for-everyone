-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: A/B Test Setup
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-a-b-test-setup/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS analysis_population;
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

-- Group experiment_assignments
SELECT variant,
       count(*) AS assignment_rows,
       count(DISTINCT user_id) AS users
FROM experiment_assignments
GROUP BY variant
ORDER BY variant;

-- Window function row_number, Join experiment_assignments and numbered
WITH numbered AS (
  SELECT user_id, variant,
         row_number() OVER (PARTITION BY user_id ORDER BY assigned_ts) AS n
  FROM experiment_assignments
)
SELECT a.variant AS first_variant,
       b.variant AS second_variant,
       count(*) AS users
FROM numbered AS a
JOIN numbered AS b USING (user_id)
WHERE a.n = 1 AND b.n = 2
GROUP BY a.variant, b.variant
ORDER BY users DESC;

-- Query experiment_assignments
SELECT user_id, variant, assigned_ts
FROM experiment_assignments
WHERE user_id IN (271, 355, 681)
ORDER BY user_id, assigned_ts;

-- Create the view analysis_population
CREATE VIEW analysis_population AS
SELECT a.user_id, a.variant, a.assigned_ts,
       u.signup_ts, u.platform, u.country
FROM clean_assignments AS a
JOIN clean_users AS u USING (user_id)
WHERE a.user_id NOT IN (
  SELECT user_id
  FROM clean_assignments
  GROUP BY user_id
  HAVING count(DISTINCT variant) > 1
);

-- UNION ALL of two queries
SELECT '1 assignment rows' AS step, count(*) AS rows_left
FROM experiment_assignments
UNION ALL
SELECT '2 distinct users', count(DISTINCT user_id)
FROM experiment_assignments
UNION ALL
SELECT '3 without test accounts', count(DISTINCT user_id)
FROM clean_assignments
UNION ALL
SELECT '4 one variant only', count(*)
FROM analysis_population;

-- Query analysis_population
SELECT count(*) FILTER (WHERE variant = 'control') AS control,
       count(*) FILTER (WHERE variant = 'treatment') AS treatment,
       round(100.0 * count(*) FILTER (WHERE variant = 'treatment') / count(*), 2) AS treatment_pct,
       round(((count(*) FILTER (WHERE variant = 'control')
             - count(*) FILTER (WHERE variant = 'treatment'))^2 / count(*))::numeric, 2) AS chi_square
FROM analysis_population;

-- Group analysis_population
SELECT country,
       count(*) AS users,
       round(100.0 * avg((variant = 'treatment')::int), 1) AS treatment_pct,
       round(((count(*) FILTER (WHERE variant = 'control')
             - count(*) FILTER (WHERE variant = 'treatment'))^2 / count(*))::numeric, 1) AS chi_square
FROM analysis_population
GROUP BY country
ORDER BY chi_square DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS analysis_population;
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
CREATE VIEW analysis_population AS
SELECT a.user_id, a.variant, a.assigned_ts,
       u.signup_ts, u.platform, u.country
FROM clean_assignments AS a
JOIN clean_users AS u USING (user_id)
WHERE a.user_id NOT IN (
  SELECT user_id
  FROM clean_assignments
  GROUP BY user_id
  HAVING count(DISTINCT variant) > 1
);

-- UNION ALL of two queries
SELECT 'platform' AS trait, platform AS level,
       count(*) FILTER (WHERE variant = 'control') AS control,
       count(*) FILTER (WHERE variant = 'treatment') AS treatment,
       round(100.0 * avg((variant = 'treatment')::int), 1) AS treatment_pct
FROM analysis_population
GROUP BY platform
UNION ALL
SELECT 'signup month', to_char(signup_ts, 'YYYY-MM'),
       count(*) FILTER (WHERE variant = 'control'),
       count(*) FILTER (WHERE variant = 'treatment'),
       round(100.0 * avg((variant = 'treatment')::int), 1)
FROM analysis_population
GROUP BY to_char(signup_ts, 'YYYY-MM')
ORDER BY 1, 2;

-- LEFT JOIN of analysis_population and clean_events
SELECT p.variant,
       count(*) AS assigned,
       count(s.user_id) AS saw_onboarding,
       round(100.0 * count(s.user_id) / count(*), 1) AS exposed_pct
FROM analysis_population AS p
LEFT JOIN (SELECT DISTINCT user_id
           FROM clean_events
           WHERE event_name = 'onboarding_start') AS s USING (user_id)
GROUP BY p.variant
ORDER BY p.variant;

-- LEFT JOIN of analysis_population and clean_events
SELECT p.variant,
       count(DISTINCT p.user_id) AS users,
       count(DISTINCT e.user_id) AS completed,
       round(100.0 * count(DISTINCT e.user_id) / count(DISTINCT p.user_id), 2) AS completion_pct
FROM analysis_population AS p
LEFT JOIN clean_events AS e
       ON e.user_id = p.user_id
      AND e.event_name = 'onboarding_complete'
      AND e.event_ts < p.signup_ts + interval '1 day'
GROUP BY p.variant
ORDER BY p.variant;
