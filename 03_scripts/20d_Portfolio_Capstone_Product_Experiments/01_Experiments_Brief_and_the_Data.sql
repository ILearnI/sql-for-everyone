-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Product Experiments
-- Lesson: Experiments: Brief and the Data
-- Database: appexp (setup: 00_setup/appexp-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/experiments-brief-and-the-data/

-- UNION ALL of two queries
SELECT 'users' AS table_name, count(*) AS row_count FROM users
UNION ALL SELECT 'events', count(*) FROM events
UNION ALL SELECT 'experiment_assignments', count(*) FROM experiment_assignments;

-- Query events
SELECT event_id, user_id, event_name, event_ts, properties
FROM events
ORDER BY event_id
LIMIT 5;

-- Query experiment_assignments
SELECT count(*) AS assignment_rows, count(DISTINCT user_id) AS users
FROM experiment_assignments;
