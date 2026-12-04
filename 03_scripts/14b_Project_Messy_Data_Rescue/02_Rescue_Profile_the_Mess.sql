-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: Profile the Mess
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-profile-the-mess/

-- Query signups_raw
SELECT count(*) AS total_rows,
       count(DISTINCT email) AS distinct_raw,
       count(DISTINCT lower(btrim(email))) AS distinct_clean
FROM signups_raw;

-- Query signups_raw
SELECT count(*) AS rows_total,
       count(CASE WHEN lower(btrim(email)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS email,
       count(CASE WHEN lower(btrim(phone)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS phone,
       count(CASE WHEN lower(btrim(country)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS country,
       count(CASE WHEN lower(btrim(dob)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS dob,
       count(CASE WHEN lower(btrim(age)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS age,
       count(CASE WHEN lower(btrim(distance_choice)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS distance,
       count(CASE WHEN lower(btrim(tshirt_size)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS tshirt,
       count(CASE WHEN lower(btrim(donation_amount)) ~ '^(|n/a|null|-|none)$' THEN 1 END) AS donation
FROM signups_raw;

-- UNION ALL of two queries
SELECT 'country' AS column_name,
       count(DISTINCT country) AS raw_spellings,
       count(DISTINCT lower(btrim(country))) AS after_lower_btrim
FROM signups_raw
UNION ALL
SELECT 'distance_choice', count(DISTINCT distance_choice), count(DISTINCT lower(btrim(distance_choice)))
FROM signups_raw
UNION ALL
SELECT 'tshirt_size', count(DISTINCT tshirt_size), count(DISTINCT lower(btrim(tshirt_size)))
FROM signups_raw
UNION ALL
SELECT 'donation_amount', count(DISTINCT donation_amount), count(DISTINCT lower(btrim(donation_amount)))
FROM signups_raw;

-- Group signups_raw
SELECT CASE WHEN submitted_at ~ '^\d{4}-\d{2}-\d{2} ' THEN 'iso'
            WHEN submitted_at ~ '^\d{1,2}/\d{1,2}/\d{4}' THEN 'dd/mm/yyyy'
            WHEN submitted_at ~ '^\d{2}-\d{2}-\d{2}$' THEN 'mm-dd-yy'
            WHEN submitted_at ~ '^\d{1,2} [A-Za-z]+ \d{4}' THEN 'd month yyyy'
            ELSE 'mon d, yyyy' END AS format,
       count(*) AS rows
FROM signups_raw
GROUP BY 1
ORDER BY 2 DESC;

-- Window function count, A CTE
WITH shapes AS (
  SELECT regexp_replace(phone, '\d', '9', 'g') AS shape,
         count(*) AS n
  FROM signups_raw
  GROUP BY 1
)
SELECT shape, n, count(*) OVER () AS shapes_in_total
FROM shapes
ORDER BY n DESC, shape
LIMIT 6;

-- Query signups_raw
SELECT min(submitted_at) AS min_date,
       max(submitted_at) AS max_date,
       count(DISTINCT donation_amount) AS amount_texts,
       count(CASE WHEN lower(btrim(full_name)) IN ('test test', 'asdf asdf', 'asdfgh', 'test user', 'test', 'xxx xxx', 'qwerty', 'mickey mouse') THEN 1 END) AS test_rows
FROM signups_raw;
