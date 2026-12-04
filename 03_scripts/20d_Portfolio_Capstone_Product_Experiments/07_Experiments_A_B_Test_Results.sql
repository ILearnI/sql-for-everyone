-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: A/B Test Results
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-a-b-test-results/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS experiment_outcomes;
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

-- Create the view experiment_outcomes
CREATE VIEW experiment_outcomes AS
SELECT p.user_id, p.variant, p.platform, p.country,
       u.acquisition_channel AS channel,
       p.signup_ts, p.assigned_ts,
       count(*) FILTER (WHERE e.event_name = 'onboarding_start') > 0 AS started,
       count(*) FILTER (WHERE e.event_name = 'onboarding_complete'
                          AND e.event_ts < p.signup_ts + interval '1 day') > 0 AS completed,
       min(e.event_ts) FILTER (WHERE e.event_name = 'onboarding_complete')
         - p.signup_ts AS time_to_complete,
       count(*) FILTER (WHERE e.event_name = 'create_habit'
                          AND e.event_ts < p.signup_ts + interval '7 days') > 0 AS habit_7d,
       count(*) FILTER (WHERE e.event_name = 'paywall_view') > 0 AS saw_paywall,
       count(*) FILTER (WHERE e.event_name = 'trial_start') > 0 AS started_trial,
       count(*) FILTER (WHERE e.event_name = 'subscribe') > 0 AS subscribed,
       coalesce(sum((e.properties ->> 'price')::numeric)
                FILTER (WHERE e.event_name = 'subscribe'), 0) AS revenue,
       count(*) FILTER (WHERE e.event_ts < p.signup_ts + interval '7 days') AS events_7d,
       count(*) FILTER (WHERE e.event_ts::date = p.signup_ts::date + 7) > 0 AS active_day7
FROM analysis_population AS p
JOIN clean_users AS u USING (user_id)
LEFT JOIN clean_events AS e USING (user_id)
GROUP BY p.user_id, p.variant, p.platform, p.country,
         u.acquisition_channel, p.signup_ts, p.assigned_ts;

-- Query experiment_outcomes
SELECT user_id, variant, completed, time_to_complete, habit_7d, revenue
FROM experiment_outcomes
ORDER BY user_id
LIMIT 5;

-- Group experiment_outcomes
SELECT variant,
       count(*) AS users,
       count(*) FILTER (WHERE completed) AS completed,
       round(100.0 * count(*) FILTER (WHERE completed) / count(*), 2) AS completion_pct
FROM experiment_outcomes
GROUP BY variant
ORDER BY variant;

-- UNION ALL of two queries, A CTE
WITH rates AS (
  SELECT 'completed onboarding' AS metric,
         100.0 * avg(completed::int) FILTER (WHERE variant = 'control') AS control,
         100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment') AS treatment
  FROM experiment_outcomes
  UNION ALL
  SELECT 'habit in 7 days',
         100.0 * avg(habit_7d::int) FILTER (WHERE variant = 'control'),
         100.0 * avg(habit_7d::int) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes
  UNION ALL
  SELECT 'saw paywall',
         100.0 * avg(saw_paywall::int) FILTER (WHERE variant = 'control'),
         100.0 * avg(saw_paywall::int) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes
  UNION ALL
  SELECT 'started trial',
         100.0 * avg(started_trial::int) FILTER (WHERE variant = 'control'),
         100.0 * avg(started_trial::int) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes
  UNION ALL
  SELECT 'subscribed',
         100.0 * avg(subscribed::int) FILTER (WHERE variant = 'control'),
         100.0 * avg(subscribed::int) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes
)
SELECT metric,
       round(control, 2) AS control_pct,
       round(treatment, 2) AS treatment_pct,
       round(treatment - control, 2) AS lift_points,
       round(100 * (treatment - control) / control, 1) AS relative_lift_pct
FROM rates
ORDER BY relative_lift_pct DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS experiment_outcomes;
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
CREATE VIEW experiment_outcomes AS
SELECT p.user_id, p.variant, p.platform, p.country,
       u.acquisition_channel AS channel,
       p.signup_ts, p.assigned_ts,
       count(*) FILTER (WHERE e.event_name = 'onboarding_start') > 0 AS started,
       count(*) FILTER (WHERE e.event_name = 'onboarding_complete'
                          AND e.event_ts < p.signup_ts + interval '1 day') > 0 AS completed,
       min(e.event_ts) FILTER (WHERE e.event_name = 'onboarding_complete')
         - p.signup_ts AS time_to_complete,
       count(*) FILTER (WHERE e.event_name = 'create_habit'
                          AND e.event_ts < p.signup_ts + interval '7 days') > 0 AS habit_7d,
       count(*) FILTER (WHERE e.event_name = 'paywall_view') > 0 AS saw_paywall,
       count(*) FILTER (WHERE e.event_name = 'trial_start') > 0 AS started_trial,
       count(*) FILTER (WHERE e.event_name = 'subscribe') > 0 AS subscribed,
       coalesce(sum((e.properties ->> 'price')::numeric)
                FILTER (WHERE e.event_name = 'subscribe'), 0) AS revenue,
       count(*) FILTER (WHERE e.event_ts < p.signup_ts + interval '7 days') AS events_7d,
       count(*) FILTER (WHERE e.event_ts::date = p.signup_ts::date + 7) > 0 AS active_day7
FROM analysis_population AS p
JOIN clean_users AS u USING (user_id)
LEFT JOIN clean_events AS e USING (user_id)
GROUP BY p.user_id, p.variant, p.platform, p.country,
         u.acquisition_channel, p.signup_ts, p.assigned_ts;

-- Group time_to_complete
SELECT variant,
       count(time_to_complete) AS finished,
       round((avg(extract(epoch FROM time_to_complete)) / 60)::numeric, 2) AS avg_minutes,
       round((percentile_cont(0.5) WITHIN GROUP
              (ORDER BY extract(epoch FROM time_to_complete)) / 60)::numeric, 2) AS median_minutes,
       round((percentile_cont(0.9) WITHIN GROUP
              (ORDER BY extract(epoch FROM time_to_complete)) / 60)::numeric, 2) AS p90_minutes
FROM experiment_outcomes
GROUP BY variant
ORDER BY variant;

-- Group experiment_outcomes
SELECT variant,
       round(100.0 * avg(active_day7::int), 2) AS day7_return_pct,
       round(avg(events_7d), 2) AS events_first_week,
       round(avg(revenue), 3) AS revenue_per_user,
       sum(revenue) AS total_revenue
FROM experiment_outcomes
GROUP BY variant
ORDER BY variant;

-- Group experiment_outcomes
SELECT variant,
       count(*) FILTER (WHERE started) AS started,
       round(100.0 * count(*) FILTER (WHERE completed) / count(*), 2) AS of_assigned_pct,
       round(100.0 * count(*) FILTER (WHERE completed AND started)
             / count(*) FILTER (WHERE started), 2) AS of_started_pct
FROM experiment_outcomes
GROUP BY variant
ORDER BY variant;

-- UNION ALL of two queries
SELECT 'platform' AS trait, platform AS level,
       count(*) FILTER (WHERE variant = 'control') AS n_control,
       count(*) FILTER (WHERE variant = 'treatment') AS n_treatment,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2) AS lift_points
FROM experiment_outcomes
GROUP BY platform
UNION ALL
SELECT 'channel', channel,
       count(*) FILTER (WHERE variant = 'control'),
       count(*) FILTER (WHERE variant = 'treatment'),
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2),
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2),
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2)
FROM experiment_outcomes
GROUP BY channel
ORDER BY trait, lift_points DESC;

-- Group experiment_outcomes
SELECT country,
       count(*) FILTER (WHERE variant = 'control') AS n_control,
       count(*) FILTER (WHERE variant = 'treatment') AS n_treatment,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2) AS lift_points
FROM experiment_outcomes
GROUP BY country
ORDER BY lift_points DESC;

-- UNION ALL of two queries, A CTE
WITH slices AS (
  SELECT 'all users' AS slice, * FROM experiment_outcomes
  UNION ALL
  SELECT 'without Brazil', * FROM experiment_outcomes WHERE country <> 'BR'
  UNION ALL
  SELECT 'Brazil only', * FROM experiment_outcomes WHERE country = 'BR'
)
SELECT slice,
       count(*) FILTER (WHERE variant = 'control') AS n_control,
       count(*) FILTER (WHERE variant = 'treatment') AS n_treatment,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2) AS lift_points,
       round(100.0 * (avg(started_trial::int) FILTER (WHERE variant = 'treatment')
                    - avg(started_trial::int) FILTER (WHERE variant = 'control')), 2) AS trial_lift
FROM slices
GROUP BY slice
ORDER BY slice;

-- Group experiment_outcomes
SELECT (assigned_ts::date - date '2026-02-01') / 7 AS test_week,
       count(*) AS users,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2) AS lift_points
FROM experiment_outcomes
GROUP BY test_week
ORDER BY test_week;

-- Group experiment_outcomes
SELECT (assigned_ts::date - date '2026-02-01') / 14 AS fortnight,
       count(*) AS users,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(completed::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(completed::int) FILTER (WHERE variant = 'treatment')
                    - avg(completed::int) FILTER (WHERE variant = 'control')), 2) AS lift_points
FROM experiment_outcomes
GROUP BY fortnight
ORDER BY fortnight;
