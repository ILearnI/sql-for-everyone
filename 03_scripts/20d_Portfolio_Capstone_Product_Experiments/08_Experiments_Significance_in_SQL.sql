-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Significance in SQL
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-significance-in-sql/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP FUNCTION IF EXISTS p_two_sided(float8);
DROP VIEW IF EXISTS ab_stats;
DROP VIEW IF EXISTS ab_counts;
DROP VIEW IF EXISTS test_outcomes;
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

-- Create the view test_outcomes
CREATE VIEW test_outcomes AS
SELECT p.user_id, p.variant, p.platform, p.country, p.assigned_ts,
       coalesce(m.done_ts < p.signup_ts + interval '1 day', false) AS completed,
       m.trial_ts IS NOT NULL AS trial_started,
       CASE WHEN m.done_ts < p.signup_ts + interval '1 day'
            THEN extract(epoch FROM m.done_ts - p.signup_ts) END AS seconds_to_complete
FROM analysis_population AS p
LEFT JOIN (
  SELECT user_id,
         min(event_ts) FILTER (WHERE event_name = 'onboarding_complete') AS done_ts,
         min(event_ts) FILTER (WHERE event_name = 'trial_start') AS trial_ts
  FROM clean_events
  GROUP BY user_id
) AS m USING (user_id);

-- Create the view ab_counts
CREATE VIEW ab_counts AS
SELECT m.metric,
       count(*) FILTER (WHERE o.variant = 'control') AS n1,
       count(*) FILTER (WHERE o.variant = 'control' AND m.flag) AS x1,
       count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
       count(*) FILTER (WHERE o.variant = 'treatment' AND m.flag) AS x2
FROM test_outcomes AS o
CROSS JOIN LATERAL (VALUES ('completion', o.completed),
                           ('trial start', o.trial_started)) AS m(metric, flag)
GROUP BY m.metric;

-- Create the view ab_stats
CREATE VIEW ab_stats AS
WITH r AS (
  SELECT metric, n1, n2,
         x1::float8 / n1 AS p1,
         x2::float8 / n2 AS p2,
         (x1 + x2)::float8 / (n1 + n2) AS pooled
  FROM ab_counts
)
SELECT metric, n1, n2, p1, p2,
       p2 - p1 AS diff,
       sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS std_err,
       sqrt(p1 * (1 - p1) / n1 + p2 * (1 - p2) / n2) AS std_err_diff,
       (p2 - p1) / sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS z
FROM r;

-- Query ab_stats
SELECT metric,
       round((100 * p1)::numeric, 2) AS control_pct,
       round((100 * p2)::numeric, 2) AS treatment_pct,
       round((100 * diff)::numeric, 2) AS lift_pp,
       round((100 * std_err)::numeric, 3) AS std_error_pp,
       round(z::numeric, 2) AS z
FROM ab_stats
ORDER BY metric;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP FUNCTION IF EXISTS p_two_sided(float8);
DROP VIEW IF EXISTS ab_stats;
DROP VIEW IF EXISTS ab_counts;
DROP VIEW IF EXISTS test_outcomes;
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
CREATE VIEW test_outcomes AS
SELECT p.user_id, p.variant, p.platform, p.country, p.assigned_ts,
       coalesce(m.done_ts < p.signup_ts + interval '1 day', false) AS completed,
       m.trial_ts IS NOT NULL AS trial_started,
       CASE WHEN m.done_ts < p.signup_ts + interval '1 day'
            THEN extract(epoch FROM m.done_ts - p.signup_ts) END AS seconds_to_complete
FROM analysis_population AS p
LEFT JOIN (
  SELECT user_id,
         min(event_ts) FILTER (WHERE event_name = 'onboarding_complete') AS done_ts,
         min(event_ts) FILTER (WHERE event_name = 'trial_start') AS trial_ts
  FROM clean_events
  GROUP BY user_id
) AS m USING (user_id);
CREATE VIEW ab_counts AS
SELECT m.metric,
       count(*) FILTER (WHERE o.variant = 'control') AS n1,
       count(*) FILTER (WHERE o.variant = 'control' AND m.flag) AS x1,
       count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
       count(*) FILTER (WHERE o.variant = 'treatment' AND m.flag) AS x2
FROM test_outcomes AS o
CROSS JOIN LATERAL (VALUES ('completion', o.completed),
                           ('trial start', o.trial_started)) AS m(metric, flag)
GROUP BY m.metric;
CREATE VIEW ab_stats AS
WITH r AS (
  SELECT metric, n1, n2,
         x1::float8 / n1 AS p1,
         x2::float8 / n2 AS p2,
         (x1 + x2)::float8 / (n1 + n2) AS pooled
  FROM ab_counts
)
SELECT metric, n1, n2, p1, p2,
       p2 - p1 AS diff,
       sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS std_err,
       sqrt(p1 * (1 - p1) / n1 + p2 * (1 - p2) / n2) AS std_err_diff,
       (p2 - p1) / sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS z
FROM r;

-- Create the function p_two_sided
CREATE FUNCTION p_two_sided(z float8) RETURNS float8
LANGUAGE sql IMMUTABLE AS $$
  SELECT 2 * exp(-t.x * t.x / 2) / sqrt(2 * pi())
         * (0.319381530 * t.k - 0.356563782 * t.k ^ 2 + 1.781477937 * t.k ^ 3
            - 1.821255978 * t.k ^ 4 + 1.330274429 * t.k ^ 5)
  FROM (SELECT abs(z) AS x, 1 / (1 + 0.2316419 * abs(z)) AS k) AS t
$$;

-- A query without a table
SELECT z,
       round(p_two_sided(z)::numeric, 4) AS p_value
FROM (VALUES (0.0::float8), (1.0), (1.645), (1.96), (2.576), (3.0)) AS v(z);

-- Query ab_stats
SELECT metric,
       round((100 * diff)::numeric, 2) AS lift_pp,
       round((100 * (diff - 1.96 * std_err_diff))::numeric, 2) AS low_pp,
       round((100 * (diff + 1.96 * std_err_diff))::numeric, 2) AS high_pp,
       round((100 * diff / p1)::numeric, 1) AS relative_pct,
       round(z::numeric, 2) AS z,
       to_char(p_two_sided(z), '0.00EEEE') AS p_value
FROM ab_stats
ORDER BY metric;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP FUNCTION IF EXISTS p_two_sided(float8);
DROP VIEW IF EXISTS ab_stats;
DROP VIEW IF EXISTS ab_counts;
DROP VIEW IF EXISTS test_outcomes;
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
CREATE VIEW test_outcomes AS
SELECT p.user_id, p.variant, p.platform, p.country, p.assigned_ts,
       coalesce(m.done_ts < p.signup_ts + interval '1 day', false) AS completed,
       m.trial_ts IS NOT NULL AS trial_started,
       CASE WHEN m.done_ts < p.signup_ts + interval '1 day'
            THEN extract(epoch FROM m.done_ts - p.signup_ts) END AS seconds_to_complete
FROM analysis_population AS p
LEFT JOIN (
  SELECT user_id,
         min(event_ts) FILTER (WHERE event_name = 'onboarding_complete') AS done_ts,
         min(event_ts) FILTER (WHERE event_name = 'trial_start') AS trial_ts
  FROM clean_events
  GROUP BY user_id
) AS m USING (user_id);
CREATE VIEW ab_counts AS
SELECT m.metric,
       count(*) FILTER (WHERE o.variant = 'control') AS n1,
       count(*) FILTER (WHERE o.variant = 'control' AND m.flag) AS x1,
       count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
       count(*) FILTER (WHERE o.variant = 'treatment' AND m.flag) AS x2
FROM test_outcomes AS o
CROSS JOIN LATERAL (VALUES ('completion', o.completed),
                           ('trial start', o.trial_started)) AS m(metric, flag)
GROUP BY m.metric;
CREATE VIEW ab_stats AS
WITH r AS (
  SELECT metric, n1, n2,
         x1::float8 / n1 AS p1,
         x2::float8 / n2 AS p2,
         (x1 + x2)::float8 / (n1 + n2) AS pooled
  FROM ab_counts
)
SELECT metric, n1, n2, p1, p2,
       p2 - p1 AS diff,
       sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS std_err,
       sqrt(p1 * (1 - p1) / n1 + p2 * (1 - p2) / n2) AS std_err_diff,
       (p2 - p1) / sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2)) AS z
FROM r;
CREATE FUNCTION p_two_sided(z float8) RETURNS float8
LANGUAGE sql IMMUTABLE AS $$
  SELECT 2 * exp(-t.x * t.x / 2) / sqrt(2 * pi())
         * (0.319381530 * t.k - 0.356563782 * t.k ^ 2 + 1.781477937 * t.k ^ 3
            - 1.821255978 * t.k ^ 4 + 1.330274429 * t.k ^ 5)
  FROM (SELECT abs(z) AS x, 1 / (1 + 0.2316419 * abs(z)) AS k) AS t
$$;

-- Query ab_stats
SELECT metric,
       round((100 * p1)::numeric, 2) AS control_pct,
       round((100 * 2.8 * std_err_diff)::numeric, 2) AS min_detectable_pp,
       ceil(2 * 2.8 ^ 2 * p1 * (1 - p1) / 0.01 ^ 2) AS users_per_group_for_1pp
FROM ab_stats
ORDER BY metric;

-- A CTE
WITH c AS (
  SELECT country,
         count(*) FILTER (WHERE variant = 'control') AS n1,
         count(*) FILTER (WHERE variant = 'control' AND trial_started) AS x1,
         count(*) FILTER (WHERE variant = 'treatment') AS n2,
         count(*) FILTER (WHERE variant = 'treatment' AND trial_started) AS x2
  FROM test_outcomes
  GROUP BY country
), r AS (
  SELECT country, x2::float8 / n2 - x1::float8 / n1 AS diff,
         sqrt((x1 + x2)::float8 / (n1 + n2) * (1 - (x1 + x2)::float8 / (n1 + n2))
              * (1.0 / n1 + 1.0 / n2)) AS se
  FROM c
), t AS (
  SELECT country, diff, diff / se AS z, p_two_sided(diff / se) AS p
  FROM r
)
SELECT country,
       round((100 * diff)::numeric, 2) AS lift_pp,
       round(z::numeric, 2) AS z,
       round(p::numeric, 4) AS p_value,
       p < 0.05 AS looks_significant,
       p < 0.05 / 9 AS survives_bonferroni
FROM t
ORDER BY p;

-- A CTE
WITH g AS (
  SELECT variant,
         count(seconds_to_complete) AS n,
         avg(seconds_to_complete) AS m,
         stddev(seconds_to_complete) AS s
  FROM test_outcomes
  GROUP BY variant
)
SELECT round(c.m::numeric, 1) AS avg_control_s,
       round(t.m::numeric, 1) AS avg_treatment_s,
       round(c.s::numeric, 1) AS sd_control_s,
       round(t.s::numeric, 1) AS sd_treatment_s,
       round(sqrt(c.s ^ 2 / c.n + t.s ^ 2 / t.n)::numeric, 2) AS std_err_s,
       round(((t.m - c.m) / sqrt(c.s ^ 2 / c.n + t.s ^ 2 / t.n))::numeric, 1) AS t_stat
FROM g AS c, g AS t
WHERE c.variant = 'control' AND t.variant = 'treatment';

-- Window function sum, A CTE
WITH daily AS (
  SELECT assigned_ts::date AS day,
         count(*) FILTER (WHERE variant = 'control') AS n1,
         count(*) FILTER (WHERE variant = 'control' AND completed) AS x1,
         count(*) FILTER (WHERE variant = 'treatment') AS n2,
         count(*) FILTER (WHERE variant = 'treatment' AND completed) AS x2
  FROM test_outcomes
  GROUP BY 1
), run AS (
  SELECT day,
         sum(n1) OVER w AS n1, sum(x1) OVER w AS x1,
         sum(n2) OVER w AS n2, sum(x2) OVER w AS x2
  FROM daily
  WINDOW w AS (ORDER BY day)
)
SELECT day, n1 + n2 AS users,
       round((100 * (x2::numeric / n2 - x1::numeric / n1)), 2) AS lift_pp,
       round(((x2::float8 / n2 - x1::float8 / n1)
              / sqrt((x1 + x2)::float8 / (n1 + n2) * (1 - (x1 + x2)::float8 / (n1 + n2))
                     * (1.0 / n1 + 1.0 / n2)))::numeric, 2) AS z
FROM run
WHERE day <= '2026-02-04' OR day = '2026-03-14'
ORDER BY day;
