-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Retention and Stickiness
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-retention-and-stickiness/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS user_days;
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

-- Create the view user_days
CREATE VIEW user_days AS
SELECT u.user_id, u.signup_ts::date AS signup_date, u.platform,
       u.acquisition_channel AS channel,
       e.event_ts::date AS day,
       e.event_ts::date - u.signup_ts::date AS age
FROM clean_users AS u
JOIN clean_events AS e USING (user_id)
GROUP BY u.user_id, u.signup_ts::date, u.platform,
         u.acquisition_channel, e.event_ts::date;

-- Query user_days
SELECT user_id, signup_date, day, age
FROM user_days
WHERE user_id = 21
ORDER BY day;

-- Group user_days
SELECT date_trunc('month', signup_date)::date AS cohort,
       count(DISTINCT user_id) AS users,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 1)
             / count(DISTINCT user_id), 1) AS day_1,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 7)
             / count(DISTINCT user_id), 1) AS day_7,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 30)
             / count(DISTINCT user_id), 1) AS day_30
FROM user_days
GROUP BY cohort
ORDER BY cohort;

-- Query user_days
SELECT count(DISTINCT user_id) AS users,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 7)
             / count(DISTINCT user_id), 1) AS exact_day_7,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age BETWEEN 1 AND 7)
             / count(DISTINCT user_id), 1) AS any_day_1_to_7,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age >= 7)
             / count(DISTINCT user_id), 1) AS day_7_or_later
FROM user_days;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS user_days;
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
CREATE VIEW user_days AS
SELECT u.user_id, u.signup_ts::date AS signup_date, u.platform,
       u.acquisition_channel AS channel,
       e.event_ts::date AS day,
       e.event_ts::date - u.signup_ts::date AS age
FROM clean_users AS u
JOIN clean_events AS e USING (user_id)
GROUP BY u.user_id, u.signup_ts::date, u.platform,
         u.acquisition_channel, e.event_ts::date;

-- Group user_days
SELECT date_trunc('month', signup_date)::date AS cohort,
       count(DISTINCT user_id) AS users,
       count(DISTINCT user_id) FILTER (WHERE age = 60) AS back_day_60,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 60)
             / count(DISTINCT user_id), 2) AS naive_pct,
       count(DISTINCT user_id) FILTER (WHERE signup_date <= date '2026-05-14' - 60) AS old_enough,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 60)
             / count(DISTINCT user_id) FILTER (WHERE signup_date <= date '2026-05-14' - 60), 2) AS fair_pct
FROM user_days
GROUP BY cohort
ORDER BY cohort;

-- A subquery on clean_users
WITH n(day_n) AS (
  VALUES (1), (2), (3), (7), (14), (21), (30), (45), (60), (90)
),
curve AS (
  SELECT day_n,
         (SELECT count(*) FROM clean_users
          WHERE signup_ts::date <= date '2026-05-14' - day_n) AS old_enough,
         (SELECT count(*) FROM user_days WHERE age = day_n) AS back
  FROM n
)
SELECT day_n, old_enough, back,
       round(100.0 * back / old_enough, 2) AS retention_pct
FROM curve
ORDER BY day_n;

-- Group user_days
SELECT date_trunc('week', signup_date)::date AS cohort_week,
       count(DISTINCT user_id) AS users,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age BETWEEN 7 AND 13)
             / count(DISTINCT user_id), 1) AS week_1,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age BETWEEN 14 AND 20)
             / count(DISTINCT user_id), 1) AS week_2,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age BETWEEN 21 AND 27)
             / count(DISTINCT user_id), 1) AS week_3,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age BETWEEN 28 AND 34)
             / count(DISTINCT user_id), 1) AS week_4
FROM user_days
GROUP BY cohort_week
ORDER BY cohort_week;

-- UNION ALL of two queries, A CTE
WITH seg AS (
  SELECT 'platform' AS cut, platform AS segment, user_id, age FROM user_days
  UNION ALL
  SELECT 'channel', channel, user_id, age FROM user_days
)
SELECT cut, segment, count(DISTINCT user_id) AS users,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 1)
             / count(DISTINCT user_id), 1) AS day_1,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 7)
             / count(DISTINCT user_id), 1) AS day_7,
       round(100.0 * count(DISTINCT user_id) FILTER (WHERE age = 30)
             / count(DISTINCT user_id), 1) AS day_30
FROM seg
GROUP BY cut, segment
ORDER BY cut DESC, day_7 DESC;

-- Group user_days
SELECT date_trunc('week', day)::date AS week,
       count(DISTINCT user_id) AS wau,
       round(count(*) / 7.0) AS avg_dau,
       round(100.0 * count(*) / 7.0 / count(DISTINCT user_id), 1) AS dau_per_wau
FROM user_days
WHERE day >= '2026-02-02' AND day < '2026-03-30'
GROUP BY week
ORDER BY week;

-- Group user_days
SELECT date_trunc('month', day)::date AS month,
       round(count(*)::numeric / count(DISTINCT day)) AS avg_dau,
       count(DISTINCT user_id) AS mau,
       round(100.0 * count(*) / count(DISTINCT day)
             / count(DISTINCT user_id), 1) AS stickiness_pct
FROM user_days
GROUP BY month
ORDER BY month;

-- A CTE
WITH u AS (
  SELECT user_id,
         count(*) FILTER (WHERE day > date '2026-03-31' - 7) AS l7,
         count(*) AS l28
  FROM user_days
  WHERE day > date '2026-03-31' - 28 AND day <= date '2026-03-31'
  GROUP BY user_id
)
SELECT l7, count(*) AS users, round(avg(l28), 1) AS avg_l28
FROM u
GROUP BY l7
ORDER BY l7;

-- A subquery on user_days
SELECT date_trunc('month', signup_date)::date AS cohort,
       count(*) AS users,
       count(*) FILTER (WHERE last_day < date '2026-05-14' - 29) AS silent_30_days,
       round(100.0 * count(*) FILTER (WHERE last_day < date '2026-05-14' - 29)
             / count(*), 1) AS churn_pct
FROM (
  SELECT user_id, signup_date, max(day) AS last_day
  FROM user_days
  GROUP BY user_id, signup_date
) AS last_seen
GROUP BY cohort
ORDER BY cohort;
