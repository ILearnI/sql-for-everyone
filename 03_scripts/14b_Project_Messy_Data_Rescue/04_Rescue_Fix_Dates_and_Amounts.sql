-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: Fix Dates and Amounts
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-fix-dates-and-amounts/

-- UNION ALL of two queries
SELECT 'slash dates' AS what, count(*) AS rows
FROM signups_raw
WHERE submitted_at ~ '^\d{1,2}/\d{1,2}/\d{4}'
UNION ALL
SELECT 'slash: change if read MM/DD', count(*)
FROM signups_raw
WHERE submitted_at ~ '^\d{1,2}/\d{1,2}/\d{4}'
  AND split_part(submitted_at, '/', 1)::int BETWEEN 1 AND 12
  AND split_part(submitted_at, '/', 2)::int BETWEEN 1 AND 12
  AND split_part(submitted_at, '/', 1) <> split_part(submitted_at, '/', 2)
UNION ALL
SELECT 'dash dates', count(*)
FROM signups_raw
WHERE submitted_at ~ '^\d\d-\d\d-\d\d$'
UNION ALL
SELECT 'dash birth dates', count(*)
FROM signups_raw
WHERE btrim(dob) ~ '^\d\d-\d\d-\d\d$'
UNION ALL
SELECT 'dash births: year after 2013', count(*)
FROM signups_raw
WHERE btrim(dob) ~ '^\d\d-\d\d-\d\d$'
  AND extract(year FROM to_date(btrim(dob), 'MM-DD-YY')) > 2013;

-- A CTE
WITH shaped AS (
  SELECT row_id, btrim(submitted_at) AS t,
         CASE WHEN btrim(submitted_at) ~ '^\d{4}-' THEN 'iso'
              WHEN btrim(submitted_at) ~ '^\d{1,2}/' THEN 'slash'
              WHEN btrim(submitted_at) ~ '^\d\d-\d\d-\d\d$' THEN 'dash'
              WHEN btrim(submitted_at) ~ '^\d' THEN 'long'
              ELSE 'us' END AS shape
  FROM signups_raw
), split AS (
  SELECT row_id, t, shape,
         CASE shape
           WHEN 'iso'   THEN regexp_match(t, '^(\d{4})-(\d\d)-(\d\d)')
           WHEN 'slash' THEN regexp_match(t, '^(\d{1,2})/(\d{1,2})/(\d{4})')
           WHEN 'dash'  THEN regexp_match(t, '^(\d\d)-(\d\d)-(\d\d)$')
           WHEN 'long'  THEN regexp_match(t, '^(\d{1,2}) ([A-Za-z]+) (\d{4})')
           ELSE              regexp_match(t, '^([A-Za-z]+) (\d{1,2}), (\d{4})')
         END AS g
  FROM shaped
), ymd AS (
  SELECT row_id, t, shape,
         CASE shape
           WHEN 'iso'   THEN ARRAY[g[1], g[2], g[3]]
           WHEN 'slash' THEN ARRAY[g[3], g[2], g[1]]
           WHEN 'dash'  THEN ARRAY['20' || g[3], g[1], g[2]]
           WHEN 'long'  THEN ARRAY[g[3], (position(lower(left(g[2], 3)) IN 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, g[1]]
           ELSE              ARRAY[g[3], (position(lower(left(g[1], 3)) IN 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, g[2]]
         END AS a
  FROM split
)
SELECT DISTINCT ON (shape) shape, t AS raw_text, a[1] AS year, a[2] AS month, a[3] AS day
FROM ymd
ORDER BY shape, row_id;

-- A CTE
WITH shaped AS (
  SELECT row_id, btrim(submitted_at) AS t,
         CASE WHEN btrim(submitted_at) ~ '^\d{4}-' THEN 'iso'
              WHEN btrim(submitted_at) ~ '^\d{1,2}/' THEN 'slash'
              WHEN btrim(submitted_at) ~ '^\d\d-\d\d-\d\d$' THEN 'dash'
              WHEN btrim(submitted_at) ~ '^\d' THEN 'long'
              ELSE 'us' END AS shape
  FROM signups_raw
), split AS (
  SELECT row_id, t, shape,
         CASE shape
           WHEN 'iso'   THEN regexp_match(t, '^(\d{4})-(\d\d)-(\d\d)')
           WHEN 'slash' THEN regexp_match(t, '^(\d{1,2})/(\d{1,2})/(\d{4})')
           WHEN 'dash'  THEN regexp_match(t, '^(\d\d)-(\d\d)-(\d\d)$')
           WHEN 'long'  THEN regexp_match(t, '^(\d{1,2}) ([A-Za-z]+) (\d{4})')
           ELSE              regexp_match(t, '^([A-Za-z]+) (\d{1,2}), (\d{4})')
         END AS g
  FROM shaped
), ymd AS (
  SELECT row_id, t, shape,
         CASE shape
           WHEN 'iso'   THEN ARRAY[g[1], g[2], g[3]]
           WHEN 'slash' THEN ARRAY[g[3], g[2], g[1]]
           WHEN 'dash'  THEN ARRAY['20' || g[3], g[1], g[2]]
           WHEN 'long'  THEN ARRAY[g[3], (position(lower(left(g[2], 3)) IN 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, g[1]]
           ELSE              ARRAY[g[3], (position(lower(left(g[1], 3)) IN 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, g[2]]
         END AS a
  FROM split
), nums AS (
  SELECT row_id, a[1]::int AS y, a[2]::int AS m, a[3]::int AS d
  FROM ymd
), checked AS (
  SELECT row_id,
         CASE WHEN y >= 1 AND m BETWEEN 1 AND 12 AND d >= 1
               AND d <= CASE WHEN m IN (4, 6, 9, 11) THEN 30
                             WHEN m = 2 THEN CASE WHEN (y % 4 = 0 AND y % 100 <> 0) OR y % 400 = 0 THEN 29 ELSE 28 END
                             ELSE 31 END
              THEN make_date(y, m, d) END AS submitted_date
  FROM nums
), graded AS (
  SELECT submitted_date,
         CASE WHEN submitted_date IS NULL THEN 'impossible'
              WHEN submitted_date BETWEEN '2025-01-06' AND '2025-09-10' THEN 'valid, in window'
              ELSE 'valid, outside window' END AS status
  FROM checked
)
SELECT status, count(*) AS rows, min(submitted_date) AS earliest, max(submitted_date) AS latest
FROM graded
GROUP BY status
ORDER BY rows DESC;

-- A CTE
WITH stripped AS (
  SELECT btrim(donation_amount) AS t,
         regexp_replace(donation_amount, '[^0-9.-]', '', 'g') AS digits
  FROM signups_raw
), amounts AS (
  SELECT CASE WHEN digits ~ '^-?\d+(\.\d+)?$' THEN digits::numeric END AS amount,
         CASE WHEN t ~ '[$]|USD' THEN 'USD'
              WHEN t ~ '€|EUR' THEN 'EUR'
              ELSE 'GBP' END AS currency
  FROM stripped
), graded AS (
  SELECT amount,
         CASE WHEN amount IS NULL OR amount = 0 THEN 'no donation'
              WHEN amount BETWEEN 1 AND 10000 THEN currency
              ELSE 'absurd' END AS kind
  FROM amounts
)
SELECT kind, count(*) AS rows, sum(amount) AS total
FROM graded
GROUP BY kind
ORDER BY rows DESC;

-- LEFT JOIN of signups_raw and alias
WITH alias(iso, pattern) AS (
  VALUES ('GB', '^(u\.?k\.?|united kingdom|untied kingdom|great britain|gb|england|scotland|wales|northern ireland|britain)$'),
         ('IE', '^(ireland|republic of ireland|eire|éire|ie)$'),
         ('US', '^(u\.?s\.?a?\.?|united states( of america)?|unted states|america)$'),
         ('DE', '^(germany|deutschland|de)$'),
         ('FR', '^(france|fr)$'),
         ('CA', '^(canada|ca)$'),
         ('AU', '^(australia|aus|au)$'),
         ('ES', '^(spain|españa|es)$'),
         ('NL', '^((the )?netherlands|holland|nl)$'),
         ('IT', '^(italy|italia|it)$'),
         ('IN', '^(india|in)$'),
         ('PL', '^(poland|polska)$'),
         ('SE', '^(sweden|sverige)$'),
         ('NZ', '^(new zealand|nz)$')
)
SELECT a.iso, count(DISTINCT btrim(r.country)) AS spellings, count(*) AS rows
FROM signups_raw r
LEFT JOIN alias a ON lower(btrim(r.country)) ~ a.pattern
GROUP BY a.iso
ORDER BY rows DESC;

-- UNION ALL of two queries, A CTE
WITH clean AS (
  SELECT CASE WHEN d ~ '^2 ?(k|km)$|^(family )?fun run$|^2k fun run$' THEN '2K'
              WHEN d ~ '^5 ?(k|km|kilometres|k run)$|^5000m$' THEN '5K'
              WHEN d ~ '^10 ?(k|km|kilometres|k run)$' THEN '10K'
              WHEN d ~ '^half$|^half[ -]marathon$|^21\.1( ?km)?$|^21k$|^13\.1 miles$|^1/2 marathon$|^hm$' THEN 'HALF' END AS distance,
         CASE WHEN s ~ '^(s|sm|sml|small)$' THEN 'S'
              WHEN s ~ '^(m|med|medium)$' THEN 'M'
              WHEN s ~ '^(l|lrg|large)$' THEN 'L'
              WHEN s ~ '^(xl|x-large|extra large)$' THEN 'XL'
              WHEN s ~ '^(xxl|2xl|xx-large)$' THEN 'XXL'
              WHEN s ~ '^(xs|x-small)$' THEN 'XS' END AS tshirt
  FROM (SELECT lower(btrim(distance_choice)) AS d, lower(btrim(tshirt_size)) AS s FROM signups_raw) x
)
SELECT 'distance' AS field, distance AS value, count(*) AS rows
FROM clean
GROUP BY distance
UNION ALL
SELECT 'tshirt', tshirt, count(*)
FROM clean
GROUP BY tshirt
ORDER BY field, rows DESC;
