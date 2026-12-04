-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Decision Memo and README
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-decision-memo-and-readme/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_robustness;
DROP VIEW IF EXISTS v_results_summary;
DROP VIEW IF EXISTS v_experiment_checks;
DROP VIEW IF EXISTS experiment_outcomes;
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

-- Create the view v_results_summary
CREATE VIEW v_results_summary AS
WITH m AS (
  SELECT v.role, v.metric,
         count(*) FILTER (WHERE o.variant = 'control') AS n1,
         count(*) FILTER (WHERE o.variant = 'control' AND v.flag) AS x1,
         count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
         count(*) FILTER (WHERE o.variant = 'treatment' AND v.flag) AS x2
  FROM experiment_outcomes AS o
  CROSS JOIN LATERAL (VALUES ('primary', 'completed onboarding', o.completed),
                             ('secondary', 'started trial', o.started_trial),
                             ('secondary', 'subscribed', o.subscribed),
                             ('guardrail', 'active on day 7', o.active_day7)) AS v(role, metric, flag)
  GROUP BY v.role, v.metric
), r AS (
  SELECT role, metric, x1::float8 / n1 AS p1, x2::float8 / n2 AS p2,
         sqrt(x1::float8 / n1 * (1 - x1::float8 / n1) / n1
            + x2::float8 / n2 * (1 - x2::float8 / n2) / n2) AS se,
         sqrt((x1 + x2)::float8 / (n1 + n2) * (1 - (x1 + x2)::float8 / (n1 + n2))
              * (1.0 / n1 + 1.0 / n2)) AS se0
  FROM m
), g AS (
  SELECT variant, count(*) AS n, avg(revenue)::float8 AS mean, stddev(revenue)::float8 AS sd
  FROM experiment_outcomes
  GROUP BY variant
)
SELECT role, metric, 'points' AS unit,
       round((100 * p1)::numeric, 2) AS control,
       round((100 * p2)::numeric, 2) AS treatment,
       round((100 * (p2 - p1))::numeric, 2) AS lift,
       round((100 * (p2 - p1 - 1.96 * se))::numeric, 2) AS low,
       round((100 * (p2 - p1 + 1.96 * se))::numeric, 2) AS high,
       round((100 * (p2 - p1) / p1)::numeric, 1) AS relative_pct,
       p_two_sided((p2 - p1) / se0) AS p_value
FROM r
UNION ALL
SELECT 'guardrail', 'revenue per user', 'dollars',
       round(c.mean::numeric, 3), round(t.mean::numeric, 3),
       round((t.mean - c.mean)::numeric, 3),
       round((t.mean - c.mean - 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((t.mean - c.mean + 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((100 * (t.mean - c.mean) / c.mean)::numeric, 1),
       p_two_sided((t.mean - c.mean) / sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))
FROM g AS c, g AS t
WHERE c.variant = 'control' AND t.variant = 'treatment';

-- Query v_results_summary
SELECT role, metric, control, treatment, lift, low, high, relative_pct,
       to_char(p_value, '0.00EEEE') AS p_value
FROM v_results_summary
ORDER BY role <> 'primary', role <> 'secondary', metric;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_robustness;
DROP VIEW IF EXISTS v_results_summary;
DROP VIEW IF EXISTS v_experiment_checks;
DROP VIEW IF EXISTS experiment_outcomes;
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
CREATE VIEW v_results_summary AS
WITH m AS (
  SELECT v.role, v.metric,
         count(*) FILTER (WHERE o.variant = 'control') AS n1,
         count(*) FILTER (WHERE o.variant = 'control' AND v.flag) AS x1,
         count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
         count(*) FILTER (WHERE o.variant = 'treatment' AND v.flag) AS x2
  FROM experiment_outcomes AS o
  CROSS JOIN LATERAL (VALUES ('primary', 'completed onboarding', o.completed),
                             ('secondary', 'started trial', o.started_trial),
                             ('secondary', 'subscribed', o.subscribed),
                             ('guardrail', 'active on day 7', o.active_day7)) AS v(role, metric, flag)
  GROUP BY v.role, v.metric
), r AS (
  SELECT role, metric, x1::float8 / n1 AS p1, x2::float8 / n2 AS p2,
         sqrt(x1::float8 / n1 * (1 - x1::float8 / n1) / n1
            + x2::float8 / n2 * (1 - x2::float8 / n2) / n2) AS se,
         sqrt((x1 + x2)::float8 / (n1 + n2) * (1 - (x1 + x2)::float8 / (n1 + n2))
              * (1.0 / n1 + 1.0 / n2)) AS se0
  FROM m
), g AS (
  SELECT variant, count(*) AS n, avg(revenue)::float8 AS mean, stddev(revenue)::float8 AS sd
  FROM experiment_outcomes
  GROUP BY variant
)
SELECT role, metric, 'points' AS unit,
       round((100 * p1)::numeric, 2) AS control,
       round((100 * p2)::numeric, 2) AS treatment,
       round((100 * (p2 - p1))::numeric, 2) AS lift,
       round((100 * (p2 - p1 - 1.96 * se))::numeric, 2) AS low,
       round((100 * (p2 - p1 + 1.96 * se))::numeric, 2) AS high,
       round((100 * (p2 - p1) / p1)::numeric, 1) AS relative_pct,
       p_two_sided((p2 - p1) / se0) AS p_value
FROM r
UNION ALL
SELECT 'guardrail', 'revenue per user', 'dollars',
       round(c.mean::numeric, 3), round(t.mean::numeric, 3),
       round((t.mean - c.mean)::numeric, 3),
       round((t.mean - c.mean - 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((t.mean - c.mean + 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((100 * (t.mean - c.mean) / c.mean)::numeric, 1),
       p_two_sided((t.mean - c.mean) / sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))
FROM g AS c, g AS t
WHERE c.variant = 'control' AND t.variant = 'treatment';

-- Create the view v_robustness
CREATE VIEW v_robustness AS
WITH s AS (
  SELECT 'everyone' AS slice, variant, completed FROM experiment_outcomes
  UNION ALL
  SELECT 'without Brazil', variant, completed FROM experiment_outcomes WHERE country <> 'BR'
  UNION ALL
  SELECT 'without early finishers', o.variant, o.completed
  FROM experiment_outcomes AS o
  WHERE NOT EXISTS (SELECT 1 FROM clean_events AS e
                    WHERE e.user_id = o.user_id
                      AND e.event_name = 'onboarding_complete'
                      AND e.event_ts < o.assigned_ts)
  UNION ALL
  SELECT 'first two weeks', variant, completed FROM experiment_outcomes WHERE assigned_ts < '2026-02-15'
  UNION ALL
  SELECT 'last two weeks', variant, completed FROM experiment_outcomes WHERE assigned_ts >= '2026-03-01'
  UNION ALL
  SELECT 'android only', variant, completed FROM experiment_outcomes WHERE platform = 'android'
  UNION ALL
  SELECT 'ios only', variant, completed FROM experiment_outcomes WHERE platform = 'ios'
), r AS (
  SELECT slice, count(*) AS users,
         avg(completed::int) FILTER (WHERE variant = 'control') AS pc,
         avg(completed::int) FILTER (WHERE variant = 'treatment') AS pt,
         count(*) FILTER (WHERE variant = 'control') AS nc,
         count(*) FILTER (WHERE variant = 'treatment') AS nt
  FROM s
  GROUP BY slice
)
SELECT slice, users,
       round((100 * (pt - pc))::numeric, 2) AS lift,
       round((100 * (pt - pc - 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt)))::numeric, 2) AS low,
       round((100 * (pt - pc + 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt)))::numeric, 2) AS high
FROM r;

-- Query v_robustness
SELECT slice, users, lift, low, high,
       low > 0 AS still_positive
FROM v_robustness
ORDER BY users DESC, slice;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_robustness;
DROP VIEW IF EXISTS v_results_summary;
DROP VIEW IF EXISTS v_experiment_checks;
DROP VIEW IF EXISTS experiment_outcomes;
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
CREATE VIEW v_results_summary AS
WITH m AS (
  SELECT v.role, v.metric,
         count(*) FILTER (WHERE o.variant = 'control') AS n1,
         count(*) FILTER (WHERE o.variant = 'control' AND v.flag) AS x1,
         count(*) FILTER (WHERE o.variant = 'treatment') AS n2,
         count(*) FILTER (WHERE o.variant = 'treatment' AND v.flag) AS x2
  FROM experiment_outcomes AS o
  CROSS JOIN LATERAL (VALUES ('primary', 'completed onboarding', o.completed),
                             ('secondary', 'started trial', o.started_trial),
                             ('secondary', 'subscribed', o.subscribed),
                             ('guardrail', 'active on day 7', o.active_day7)) AS v(role, metric, flag)
  GROUP BY v.role, v.metric
), r AS (
  SELECT role, metric, x1::float8 / n1 AS p1, x2::float8 / n2 AS p2,
         sqrt(x1::float8 / n1 * (1 - x1::float8 / n1) / n1
            + x2::float8 / n2 * (1 - x2::float8 / n2) / n2) AS se,
         sqrt((x1 + x2)::float8 / (n1 + n2) * (1 - (x1 + x2)::float8 / (n1 + n2))
              * (1.0 / n1 + 1.0 / n2)) AS se0
  FROM m
), g AS (
  SELECT variant, count(*) AS n, avg(revenue)::float8 AS mean, stddev(revenue)::float8 AS sd
  FROM experiment_outcomes
  GROUP BY variant
)
SELECT role, metric, 'points' AS unit,
       round((100 * p1)::numeric, 2) AS control,
       round((100 * p2)::numeric, 2) AS treatment,
       round((100 * (p2 - p1))::numeric, 2) AS lift,
       round((100 * (p2 - p1 - 1.96 * se))::numeric, 2) AS low,
       round((100 * (p2 - p1 + 1.96 * se))::numeric, 2) AS high,
       round((100 * (p2 - p1) / p1)::numeric, 1) AS relative_pct,
       p_two_sided((p2 - p1) / se0) AS p_value
FROM r
UNION ALL
SELECT 'guardrail', 'revenue per user', 'dollars',
       round(c.mean::numeric, 3), round(t.mean::numeric, 3),
       round((t.mean - c.mean)::numeric, 3),
       round((t.mean - c.mean - 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((t.mean - c.mean + 1.96 * sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))::numeric, 3),
       round((100 * (t.mean - c.mean) / c.mean)::numeric, 1),
       p_two_sided((t.mean - c.mean) / sqrt(c.sd ^ 2 / c.n + t.sd ^ 2 / t.n))
FROM g AS c, g AS t
WHERE c.variant = 'control' AND t.variant = 'treatment';
CREATE VIEW v_robustness AS
WITH s AS (
  SELECT 'everyone' AS slice, variant, completed FROM experiment_outcomes
  UNION ALL
  SELECT 'without Brazil', variant, completed FROM experiment_outcomes WHERE country <> 'BR'
  UNION ALL
  SELECT 'without early finishers', o.variant, o.completed
  FROM experiment_outcomes AS o
  WHERE NOT EXISTS (SELECT 1 FROM clean_events AS e
                    WHERE e.user_id = o.user_id
                      AND e.event_name = 'onboarding_complete'
                      AND e.event_ts < o.assigned_ts)
  UNION ALL
  SELECT 'first two weeks', variant, completed FROM experiment_outcomes WHERE assigned_ts < '2026-02-15'
  UNION ALL
  SELECT 'last two weeks', variant, completed FROM experiment_outcomes WHERE assigned_ts >= '2026-03-01'
  UNION ALL
  SELECT 'android only', variant, completed FROM experiment_outcomes WHERE platform = 'android'
  UNION ALL
  SELECT 'ios only', variant, completed FROM experiment_outcomes WHERE platform = 'ios'
), r AS (
  SELECT slice, count(*) AS users,
         avg(completed::int) FILTER (WHERE variant = 'control') AS pc,
         avg(completed::int) FILTER (WHERE variant = 'treatment') AS pt,
         count(*) FILTER (WHERE variant = 'control') AS nc,
         count(*) FILTER (WHERE variant = 'treatment') AS nt
  FROM s
  GROUP BY slice
)
SELECT slice, users,
       round((100 * (pt - pc))::numeric, 2) AS lift,
       round((100 * (pt - pc - 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt)))::numeric, 2) AS low,
       round((100 * (pt - pc + 1.96 * sqrt(pc * (1 - pc) / nc + pt * (1 - pt) / nt)))::numeric, 2) AS high
FROM r;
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

-- UNION ALL of two queries, A CTE
WITH rules AS (
  SELECT 1 AS n, 'primary metric clearly above zero' AS rule,
         format('interval from %s points', low) AS evidence,
         low > 0 AS ok
  FROM v_results_summary WHERE metric = 'completed onboarding'
  UNION ALL
  SELECT 2, 'big enough to matter, at least 2 points',
         format('lift of %s points', lift), lift >= 2
  FROM v_results_summary WHERE metric = 'completed onboarding'
  UNION ALL
  SELECT 3, 'next funnel step also up',
         format('trial start from %s points', low), low > 0
  FROM v_results_summary WHERE metric = 'started trial'
  UNION ALL
  SELECT 4, 'no guardrail clearly worse',
         format('%s of %s intervals reach above zero', count(*) FILTER (WHERE high > 0), count(*)),
         bool_and(high > 0)
  FROM v_results_summary WHERE role = 'guardrail'
  UNION ALL
  SELECT 5, 'holds in every slice we checked',
         format('%s of %s slices have an interval above zero', count(*) FILTER (WHERE low > 0), count(*)),
         bool_and(low > 0)
  FROM v_robustness
  UNION ALL
  SELECT 6, 'no unexplained health check failure',
         format('%s of %s checks fail, %s unexplained', fails, total, unexplained),
         unexplained = 0
  FROM (SELECT count(*) FILTER (WHERE NOT passed) AS fails,
               count(*) AS total,
               count(*) FILTER (WHERE NOT passed
                                  AND check_name NOT LIKE 'sample ratio, worst country%'
                                  AND check_name NOT IN ('people in both variants',
                                                         'finished before assignment was logged')) AS unexplained
        FROM v_experiment_checks) AS c
)
SELECT n, rule, evidence,
       CASE WHEN ok THEN 'pass' ELSE 'FAIL' END AS result
FROM rules
UNION ALL
SELECT 7, 'decision',
       format('%s of %s rules pass', count(*) FILTER (WHERE ok), count(*)),
       CASE WHEN bool_and(ok) THEN 'SHIP'
            WHEN bool_and(ok) FILTER (WHERE n IN (4, 6)) THEN 'ITERATE'
            ELSE 'HOLD' END
FROM rules
ORDER BY n;

-- Query v_results_summary
SELECT format('%s: %s to %s, lift %s %s (interval %s to %s)',
              metric, control, treatment, lift, unit, low, high) AS evidence_line
FROM v_results_summary
ORDER BY role <> 'primary', role <> 'secondary', metric;

-- Window function row_number, UNION ALL of two queries
SELECT line
FROM (
  SELECT 0 AS o, '| metric | control | treatment | lift | 95% interval |' AS line
  UNION ALL
  SELECT 1, '|---|---|---|---|---|'
  UNION ALL
  SELECT 1 + row_number() OVER (ORDER BY role <> 'primary', role <> 'secondary', metric),
         format('| %s | %s | %s | %s | %s to %s |', metric, control, treatment, lift, low, high)
  FROM v_results_summary
) AS t
ORDER BY o;

-- A subquery on clean_users
SELECT object, rows, expected, rows = expected AS ok
FROM (VALUES ('clean_users',         (SELECT count(*) FROM clean_users),         24850),
             ('clean_events',        (SELECT count(*) FROM clean_events),        276605),
             ('analysis_population', (SELECT count(*) FROM analysis_population), 12245),
             ('experiment_outcomes', (SELECT count(*) FROM experiment_outcomes), 12245),
             ('v_results_summary',   (SELECT count(*) FROM v_results_summary),   5),
             ('v_robustness',        (SELECT count(*) FROM v_robustness),        7),
             ('v_experiment_checks', (SELECT count(*) FROM v_experiment_checks), 13)) AS t(object, rows, expected)
ORDER BY object;
