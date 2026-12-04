-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Funnels
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-funnels/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS user_funnel;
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

-- Create the view user_funnel
CREATE VIEW user_funnel AS
SELECT u.user_id, u.platform, u.country, u.acquisition_channel, u.signup_ts,
       min(e.event_ts) FILTER (WHERE e.event_name = 'app_open') AS t_open,
       min(e.event_ts) FILTER (WHERE e.event_name = 'onboarding_complete') AS t_complete,
       min(e.event_ts) FILTER (WHERE e.event_name = 'create_habit') AS t_habit,
       min(e.event_ts) FILTER (WHERE e.event_name = 'paywall_view') AS t_paywall,
       min(e.event_ts) FILTER (WHERE e.event_name = 'trial_start') AS t_trial,
       min(e.event_ts) FILTER (WHERE e.event_name = 'subscribe') AS t_sub
FROM clean_users AS u
LEFT JOIN clean_events AS e USING (user_id)
GROUP BY u.user_id, u.platform, u.country, u.acquisition_channel, u.signup_ts;

-- Query user_funnel
SELECT user_id, t_open, t_complete, t_paywall, t_trial
FROM user_funnel
ORDER BY user_id
LIMIT 5;

-- Window function lag, first_value, UNION ALL of two queries
WITH steps AS (
  SELECT 1 AS n, 'app_open' AS step, count(t_open) AS users FROM user_funnel
  UNION ALL SELECT 2, 'onboarding_complete', count(t_complete) FROM user_funnel
  UNION ALL SELECT 3, 'paywall_view', count(t_paywall) FROM user_funnel
  UNION ALL SELECT 4, 'trial_start', count(t_trial) FROM user_funnel
  UNION ALL SELECT 5, 'subscribe', count(t_sub) FROM user_funnel
)
SELECT step, users,
       lag(users) OVER w - users AS lost,
       round(100.0 * users / lag(users) OVER w, 1) AS step_pct,
       round(100.0 * users / first_value(users) OVER w, 1) AS overall_pct
FROM steps
WINDOW w AS (ORDER BY n)
ORDER BY n;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS user_funnel;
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
CREATE VIEW user_funnel AS
SELECT u.user_id, u.platform, u.country, u.acquisition_channel, u.signup_ts,
       min(e.event_ts) FILTER (WHERE e.event_name = 'app_open') AS t_open,
       min(e.event_ts) FILTER (WHERE e.event_name = 'onboarding_complete') AS t_complete,
       min(e.event_ts) FILTER (WHERE e.event_name = 'create_habit') AS t_habit,
       min(e.event_ts) FILTER (WHERE e.event_name = 'paywall_view') AS t_paywall,
       min(e.event_ts) FILTER (WHERE e.event_name = 'trial_start') AS t_trial,
       min(e.event_ts) FILTER (WHERE e.event_name = 'subscribe') AS t_sub
FROM clean_users AS u
LEFT JOIN clean_events AS e USING (user_id)
GROUP BY u.user_id, u.platform, u.country, u.acquisition_channel, u.signup_ts;

-- Query user_funnel
SELECT count(*) AS signed_up,
       count(*) FILTER (WHERE t_complete >= t_open) AS completed,
       count(*) FILTER (WHERE t_paywall >= t_complete) AS saw_paywall,
       count(*) FILTER (WHERE t_trial >= t_paywall
                          AND t_paywall >= t_complete) AS trial,
       count(*) FILTER (WHERE t_sub >= t_trial
                          AND t_trial >= t_paywall
                          AND t_paywall >= t_complete) AS subscribed
FROM user_funnel;

-- Query user_funnel
SELECT count(*) FILTER (WHERE t_habit IS NOT NULL) AS made_habit,
       count(*) FILTER (WHERE t_paywall IS NOT NULL) AS saw_paywall,
       count(*) FILTER (WHERE t_trial IS NOT NULL) AS started_trial,
       count(*) FILTER (WHERE t_sub IS NOT NULL) AS subscribed
FROM user_funnel
WHERE t_complete IS NULL;

-- Query clean_events
SELECT count(*) AS paywall_views,
       count(DISTINCT user_id) AS people,
       count(*) - count(DISTINCT user_id) AS repeat_views
FROM clean_events
WHERE event_name = 'paywall_view';

-- UNION ALL of two queries, A CTE
WITH took AS (
  SELECT 1 AS n, 'open to complete' AS step, t_complete - t_open AS d
  FROM user_funnel WHERE t_complete >= t_open
  UNION ALL
  SELECT 2, 'complete to paywall', t_paywall - t_complete
  FROM user_funnel WHERE t_paywall >= t_complete
  UNION ALL
  SELECT 3, 'paywall to trial', t_trial - t_paywall
  FROM user_funnel WHERE t_trial >= t_paywall
  UNION ALL
  SELECT 4, 'trial to subscribe', t_sub - t_trial
  FROM user_funnel WHERE t_sub >= t_trial
)
SELECT step, count(*) AS people,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY d) AS median,
       percentile_cont(0.9) WITHIN GROUP (ORDER BY d) AS p90
FROM took
GROUP BY n, step
ORDER BY n;

-- Query user_funnel
SELECT count(t_trial) AS trial_ever,
       count(*) FILTER (WHERE t_trial <= signup_ts + interval '7 days') AS trial_7d,
       count(*) FILTER (WHERE t_trial <= signup_ts + interval '14 days') AS trial_14d,
       count(t_sub) AS sub_ever,
       count(*) FILTER (WHERE t_sub <= signup_ts + interval '7 days') AS sub_7d,
       count(*) FILTER (WHERE t_sub <= signup_ts + interval '14 days') AS sub_14d
FROM user_funnel;

-- Group user_funnel
SELECT platform, count(*) AS people,
       round(100.0 * count(t_complete) / count(*), 1) AS completed_pct,
       round(100.0 * count(t_paywall) / count(t_complete), 1) AS paywall_pct,
       round(100.0 * count(t_trial) / count(t_paywall), 1) AS trial_pct,
       round(100.0 * count(t_sub) / count(t_trial), 1) AS paid_pct,
       round(100.0 * count(t_sub) / count(*), 2) AS overall_pct
FROM user_funnel
GROUP BY platform
ORDER BY platform;

-- Group user_funnel
SELECT acquisition_channel, count(*) AS people,
       round(100.0 * count(t_complete) / count(*), 1) AS completed_pct,
       round(100.0 * count(t_complete) / count(*)
             - 100.0 * sum(count(t_complete)) OVER () / sum(count(*)) OVER (), 1) AS vs_average,
       round(100.0 * count(t_sub) / count(*), 2) AS subscribed_pct
FROM user_funnel
GROUP BY acquisition_channel
ORDER BY completed_pct DESC;

-- Window function rank
SELECT country, count(*) AS people,
       round(100.0 * count(t_complete) / count(*), 1) AS completed_pct,
       round(100.0 * count(t_sub) / count(*), 2) AS subscribed_pct,
       rank() OVER (ORDER BY count(t_sub)::numeric / count(*) DESC) AS rnk
FROM user_funnel
GROUP BY country
ORDER BY rnk;
