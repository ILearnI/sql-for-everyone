-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: The Brief and the Raw File
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-the-brief-and-the-raw-file/

-- Query signups_raw
SELECT row_id, submitted_at, full_name, email, country, donation_amount
FROM signups_raw
ORDER BY row_id
LIMIT 6;

-- Query information_schema
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_name = 'signups_raw'
ORDER BY ordinal_position;

-- Query signups_raw
SELECT count(*) AS raw_rows, count(DISTINCT email) AS distinct_emails
FROM signups_raw;
