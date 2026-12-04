-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Segments and Sanity Checks
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-segments-and-sanity-checks/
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

-- Group experiment_outcomes
SELECT country,
       count(*) AS users,
       round(100.0 * count(*) FILTER (WHERE variant = 'treatment') / count(*), 1) AS treatment_pct,
       round(((count(*) FILTER (WHERE variant = 'treatment')
             - count(*) FILTER (WHERE variant = 'control')) ^ 2 / count(*))::numeric, 2) AS chi_square
FROM experiment_outcomes
GROUP BY country
ORDER BY chi_square DESC;

-- UNION ALL of two queries, A CTE
WITH t AS (
  SELECT 'channel' AS trait, channel AS segment, variant FROM experiment_outcomes
  UNION ALL
  SELECT 'platform', platform, variant FROM experiment_outcomes
)
SELECT trait, segment,
       count(*) AS users,
       round(100.0 * count(*) FILTER (WHERE variant = 'treatment') / count(*), 1) AS treatment_pct,
       round(((count(*) FILTER (WHERE variant = 'treatment')
             - count(*) FILTER (WHERE variant = 'control')) ^ 2 / count(*))::numeric, 2) AS chi_square
FROM t
GROUP BY trait, segment
ORDER BY chi_square DESC;

-- Join clean_assignments and clean_users
SELECT count(*) FILTER (WHERE a.assigned_ts < u.signup_ts) AS before_signup,
       count(*) FILTER (WHERE a.assigned_ts >= '2026-03-15') AS after_window,
       count(*) FILTER (WHERE a.assigned_ts - u.signup_ts > interval '90 seconds') AS slow,
       count(*) AS assignment_rows,
       count(DISTINCT a.user_id) AS users
FROM clean_assignments AS a
JOIN clean_users AS u USING (user_id);

-- LEFT JOIN of experiment_outcomes and clean_events
SELECT o.variant,
       count(DISTINCT o.user_id) FILTER (WHERE e.event_id IS NOT NULL) AS finished_early,
       round(100.0 * count(DISTINCT o.user_id) FILTER (WHERE e.event_id IS NOT NULL)
             / count(DISTINCT o.user_id), 2) AS pct_of_arm
FROM experiment_outcomes AS o
LEFT JOIN clean_events AS e
  ON e.user_id = o.user_id
 AND e.event_name = 'onboarding_complete'
 AND e.event_ts < o.assigned_ts
GROUP BY o.variant
ORDER BY o.variant;

-- CROSS JOIN of experiment_outcomes and generate_series, A CTE
WITH fake AS (
  SELECT s AS split,
         get_byte(decode(md5(user_id::text || '-' || s), 'hex'), 0) % 2 AS half,
         completed
  FROM experiment_outcomes
  CROSS JOIN generate_series(1, 10) AS s
  WHERE variant = 'control'
)
SELECT split,
       count(*) FILTER (WHERE half = 0) AS n_a,
       count(*) FILTER (WHERE half = 1) AS n_b,
       round(100.0 * (avg(completed::int) FILTER (WHERE half = 1)
                    - avg(completed::int) FILTER (WHERE half = 0)), 2) AS gap_points
FROM fake
GROUP BY split
ORDER BY split;

-- Join experiment_outcomes and clean_events
SELECT e.properties ->> 'app_version' AS app_version,
       count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'control') AS users_control,
       count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'treatment') AS users_treatment,
       round(count(*) FILTER (WHERE o.variant = 'control')::numeric
             / count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'control'), 2) AS per_user_control,
       round(count(*) FILTER (WHERE o.variant = 'treatment')::numeric
             / count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'treatment'), 2) AS per_user_treatment
FROM experiment_outcomes AS o
JOIN clean_events AS e USING (user_id)
GROUP BY 1
ORDER BY 1;

-- Join clean_events and experiment_outcomes and burst, A CTE
WITH burst AS (
  SELECT user_id, max(c) AS peak
  FROM (SELECT user_id, count(*) AS c
        FROM clean_events
        GROUP BY user_id, date_trunc('minute', event_ts)) AS m
  GROUP BY user_id
)
SELECT o.variant,
       max(o.events_7d) AS max_events_7d,
       percentile_cont(0.99) WITHIN GROUP (ORDER BY o.events_7d) AS p99_events_7d,
       max(b.peak) AS peak_per_minute,
       count(*) FILTER (WHERE o.events_7d > 50) AS over_50
FROM experiment_outcomes AS o
JOIN burst AS b USING (user_id)
GROUP BY o.variant
ORDER BY o.variant;

-- UNION ALL of two queries
SELECT 'everyone' AS grp,
       count(*) AS users,
       round(100.0 * avg(started_trial::int) FILTER (WHERE variant = 'control'), 2) AS control_pct,
       round(100.0 * avg(started_trial::int) FILTER (WHERE variant = 'treatment'), 2) AS treatment_pct,
       round(100.0 * (avg(started_trial::int) FILTER (WHERE variant = 'treatment')
                    - avg(started_trial::int) FILTER (WHERE variant = 'control')), 2) AS lift_points
FROM experiment_outcomes
UNION ALL
SELECT CASE WHEN completed THEN 'finished onboarding' ELSE 'did not finish' END,
       count(*),
       round(100.0 * avg(started_trial::int) FILTER (WHERE variant = 'control'), 2),
       round(100.0 * avg(started_trial::int) FILTER (WHERE variant = 'treatment'), 2),
       round(100.0 * (avg(started_trial::int) FILTER (WHERE variant = 'treatment')
                    - avg(started_trial::int) FILTER (WHERE variant = 'control')), 2)
FROM experiment_outcomes
GROUP BY completed
ORDER BY lift_points DESC;

-- A CTE
WITH c AS (
  SELECT country,
         count(*) AS n,
         avg(started_trial::int) FILTER (WHERE variant = 'treatment')
       - avg(started_trial::int) FILTER (WHERE variant = 'control') AS lift
  FROM experiment_outcomes
  GROUP BY country
)
SELECT round(100 * sum(n * lift) / sum(n), 2) AS country_adjusted_lift,
       (SELECT round(100 * (avg(started_trial::int) FILTER (WHERE variant = 'treatment')
                          - avg(started_trial::int) FILTER (WHERE variant = 'control')), 2)
        FROM experiment_outcomes) AS raw_lift,
       count(*) FILTER (WHERE lift < 0) AS countries_going_down,
       count(*) AS countries
FROM c;

-- UNION ALL of two queries, A CTE
WITH segs AS (
  SELECT 'platform' AS dim, platform AS segment, variant, completed FROM experiment_outcomes
  UNION ALL
  SELECT 'channel', channel, variant, completed FROM experiment_outcomes
  UNION ALL
  SELECT 'country', country, variant, completed FROM experiment_outcomes
), r AS (
  SELECT dim, segment,
         count(*) AS users,
         count(*) FILTER (WHERE variant = 'control') AS nc,
         count(*) FILTER (WHERE variant = 'treatment') AS nt,
         avg(completed::int) FILTER (WHERE variant = 'control') AS pc,
         avg(completed::int) FILTER (WHERE variant = 'treatment') AS pt
  FROM segs
  GROUP BY dim, segment
), o AS (
  SELECT avg(completed::int) FILTER (WHERE variant = 'treatment')
       - avg(completed::int) FILTER (WHERE variant = 'control') AS overall
  FROM experiment_outcomes
)
SELECT dim, segment, users,
       round(100 * (pt - pc), 2) AS lift_points,
       round(100 * 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt), 2) AS margin_points,
       abs(pt - pc - overall) > 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt) AS differs
FROM r, o
ORDER BY differs DESC, dim, lift_points DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_experiment_checks;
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

-- Create the view v_experiment_checks
CREATE VIEW v_experiment_checks AS
WITH srm AS (
  SELECT 'all users' AS grp, count(*) AS n,
         count(*) FILTER (WHERE variant = 'treatment') AS nt
  FROM experiment_outcomes
  UNION ALL
  SELECT 'country ' || country, count(*), count(*) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes GROUP BY country
  UNION ALL
  SELECT 'channel ' || channel, count(*), count(*) FILTER (WHERE variant = 'treatment')
  FROM experiment_outcomes GROUP BY channel
), chi AS (
  SELECT grp, round(((2 * nt - n) ^ 2 / n)::numeric, 2) AS chi FROM srm
), fake AS (
  SELECT s, get_byte(decode(md5(user_id::text || '-' || s), 'hex'), 0) % 2 AS half, completed
  FROM experiment_outcomes CROSS JOIN generate_series(1, 10) AS s
  WHERE variant = 'control'
), aa AS (
  SELECT s, 100 * abs(avg(completed::int) FILTER (WHERE half = 1)
                    - avg(completed::int) FILTER (WHERE half = 0)) AS gap
  FROM fake GROUP BY s
), ver AS (
  SELECT e.properties ->> 'app_version' AS version,
         (count(*) FILTER (WHERE o.variant = 'treatment')::numeric
            / count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'treatment'))
       / (count(*) FILTER (WHERE o.variant = 'control')::numeric
            / count(DISTINCT o.user_id) FILTER (WHERE o.variant = 'control')) AS ratio
  FROM experiment_outcomes AS o JOIN clean_events AS e USING (user_id)
  GROUP BY 1
)
SELECT 'sample ratio, all users' AS check_name, 'at most 3.84' AS expected,
       chi::text AS actual, chi <= 3.84 AS passed
FROM chi WHERE grp = 'all users'
UNION ALL
(SELECT 'sample ratio, worst ' || grp, 'at most 10.83', chi::text, chi <= 10.83
 FROM chi WHERE grp LIKE 'country%' ORDER BY chi DESC LIMIT 1)
UNION ALL
(SELECT 'sample ratio, worst ' || grp, 'at most 10.83', chi::text, chi <= 10.83
 FROM chi WHERE grp LIKE 'channel%' ORDER BY chi DESC LIMIT 1)
UNION ALL
SELECT 'people in both variants', '0', count(*)::text, count(*) = 0
FROM (SELECT user_id FROM clean_assignments
      GROUP BY user_id HAVING count(DISTINCT variant) > 1) AS d
UNION ALL
SELECT 'assigned before signup', '0', count(*)::text, count(*) = 0
FROM analysis_population WHERE assigned_ts < signup_ts
UNION ALL
SELECT 'assigned outside 1 Feb to 14 Mar', '0', count(*)::text, count(*) = 0
FROM analysis_population
WHERE assigned_ts < '2026-02-01' OR assigned_ts >= '2026-03-15'
UNION ALL
SELECT 'finished before assignment was logged', '0',
       count(DISTINCT o.user_id)::text, count(DISTINCT o.user_id) = 0
FROM experiment_outcomes AS o
JOIN clean_events AS e ON e.user_id = o.user_id
 AND e.event_name = 'onboarding_complete' AND e.event_ts < o.assigned_ts
UNION ALL
SELECT 'platform mix gap, points', 'at most 2',
       round(100 * abs(avg((platform = 'android')::int) FILTER (WHERE variant = 'treatment')
                     - avg((platform = 'android')::int) FILTER (WHERE variant = 'control')), 2)::text,
       100 * abs(avg((platform = 'android')::int) FILTER (WHERE variant = 'treatment')
               - avg((platform = 'android')::int) FILTER (WHERE variant = 'control')) <= 2
FROM experiment_outcomes
UNION ALL
SELECT 'A/A test, biggest fake gap, points', 'at most 3', round(max(gap), 2)::text, max(gap) <= 3
FROM aa
UNION ALL
SELECT 'events per user by version, treatment / control', '0.90 to 1.10',
       round(min(ratio), 2) || ' to ' || round(max(ratio), 2),
       min(ratio) >= 0.9 AND max(ratio) <= 1.1
FROM ver
UNION ALL
SELECT 'most events in one minute', 'at most 20', max(c)::text, max(c) <= 20
FROM (SELECT count(*) AS c FROM clean_events
      GROUP BY user_id, date_trunc('minute', event_ts)) AS m
UNION ALL
SELECT 'most events in the first 7 days', 'at most 100', max(events_7d)::text, max(events_7d) <= 100
FROM experiment_outcomes
UNION ALL
SELECT 'duplicate events left', '0', count(*)::text, count(*) = 0
FROM (SELECT 1 FROM clean_events
      GROUP BY user_id, event_name, event_ts HAVING count(*) > 1) AS dup;

-- Query v_experiment_checks
SELECT check_name, expected, actual,
       CASE WHEN passed THEN 'pass' ELSE 'FAIL' END AS result
FROM v_experiment_checks
ORDER BY passed, check_name;
