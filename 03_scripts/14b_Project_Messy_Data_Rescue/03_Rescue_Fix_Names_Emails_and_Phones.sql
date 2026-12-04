-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: Fix Names, Emails and Phones
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-fix-names-emails-and-phones/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- A CTE
WITH step1 AS (
  SELECT row_id, full_name AS raw_name,
         btrim(regexp_replace(full_name, '\s+', ' ', 'g')) AS tidy
  FROM signups_raw
),
step2 AS (
  SELECT row_id, raw_name,
         CASE WHEN tidy LIKE '%,%'
              THEN btrim(split_part(tidy, ',', 2)) || ' ' || btrim(split_part(tidy, ',', 1))
              ELSE tidy END AS first_last
  FROM step1
)
SELECT row_id,
       '[' || raw_name || ']' AS before,
       '[' || initcap(lower(first_last)) || ']' AS after
FROM step2
WHERE row_id IN (12, 41, 47, 52, 72, 89)
ORDER BY row_id;

-- LEFT JOIN of signups_raw and lowered, A CTE
WITH lowered AS (
  SELECT row_id, email AS raw_email, lower(btrim(email)) AS e0
  FROM signups_raw
),
no_blank AS (
  SELECT row_id, raw_email,
         CASE WHEN e0 IN ('', 'n/a', 'null', '-', 'none') THEN NULL
              WHEN e0 NOT LIKE '%@%'
              THEN regexp_replace(e0, '(gmail|hotmail|outlook|yahoo|icloud)\.com$', '@\1.com')
              ELSE e0 END AS e1
  FROM lowered
),
fixed AS (
  SELECT n.row_id, n.raw_email,
         split_part(n.e1, '@', 1) || '@' || COALESCE(f.good, split_part(n.e1, '@', 2)) AS e2
  FROM no_blank AS n
  LEFT JOIN (VALUES ('gmial.com', 'gmail.com'), ('gmal.com', 'gmail.com'), ('gamil.com', 'gmail.com'),
                    ('gmail.con', 'gmail.com'), ('gmail.co', 'gmail.com'), ('hotmial.com', 'hotmail.com'),
                    ('hotmai.com', 'hotmail.com'), ('hotmail.con', 'hotmail.com'),
                    ('hotmail.co.ukk', 'hotmail.co.uk'), ('hotmial.co.uk', 'hotmail.co.uk'),
                    ('yahooo.com', 'yahoo.com'), ('yaho.com', 'yahoo.com'), ('yahoo.co.ukk', 'yahoo.co.uk'),
                    ('yahooo.co.uk', 'yahoo.co.uk'), ('outlok.com', 'outlook.com'), ('outloo.com', 'outlook.com'),
                    ('iclod.com', 'icloud.com'), ('icloud.con', 'icloud.com')) AS f(bad, good)
         ON f.bad = split_part(n.e1, '@', 2)
)
SELECT row_id, '[' || raw_email || ']' AS before, e2 AS after
FROM fixed
WHERE row_id IN (52, 62, 68, 70, 119, 222, 353)
ORDER BY row_id;

-- Create the view country_fix
CREATE VIEW country_fix AS
WITH alias(alias, iso) AS (
  VALUES ('uk', 'GB'), ('u.k.', 'GB'), ('u.k', 'GB'), ('england', 'GB'), ('wales', 'GB'),
         ('scotland', 'GB'), ('northern ireland', 'GB'), ('great britain', 'GB'), ('britain', 'GB'),
         ('untied kingdom', 'GB'), ('usa', 'US'), ('u.s.', 'US'), ('u.s.a.', 'US'),
         ('united states of america', 'US'), ('america', 'US'), ('unted states', 'US'),
         ('republic of ireland', 'IE'), ('eire', 'IE'), ('éire', 'IE'), ('deutschland', 'DE'),
         ('españa', 'ES'), ('the netherlands', 'NL'), ('holland', 'NL'), ('polska', 'PL'),
         ('italia', 'IT'), ('sverige', 'SE'), ('aus', 'AU')
),
lookup AS (
  SELECT alias, iso FROM alias
  UNION ALL SELECT lower(name), iso_code FROM countries
  UNION ALL SELECT lower(iso_code), iso_code FROM countries
),
phones AS (
  SELECT row_id, lower(btrim(country)) AS c, btrim(phone) AS ph,
         regexp_replace(regexp_replace(phone, '\D', '', 'g'), '^00', '') AS intl
  FROM signups_raw
)
SELECT p.row_id,
       COALESCE(l.iso, k.iso_code) AS country_iso
FROM phones AS p
LEFT JOIN lookup AS l ON l.alias = p.c
LEFT JOIN countries AS k ON l.iso IS NULL
                        AND p.ph ~ '^(\+|00)'
                        AND k.dialing_code <> '1'
                        AND p.intl LIKE k.dialing_code || '%';

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
CREATE VIEW country_fix AS
WITH alias(alias, iso) AS (
  VALUES ('uk', 'GB'), ('u.k.', 'GB'), ('u.k', 'GB'), ('england', 'GB'), ('wales', 'GB'),
         ('scotland', 'GB'), ('northern ireland', 'GB'), ('great britain', 'GB'), ('britain', 'GB'),
         ('untied kingdom', 'GB'), ('usa', 'US'), ('u.s.', 'US'), ('u.s.a.', 'US'),
         ('united states of america', 'US'), ('america', 'US'), ('unted states', 'US'),
         ('republic of ireland', 'IE'), ('eire', 'IE'), ('éire', 'IE'), ('deutschland', 'DE'),
         ('españa', 'ES'), ('the netherlands', 'NL'), ('holland', 'NL'), ('polska', 'PL'),
         ('italia', 'IT'), ('sverige', 'SE'), ('aus', 'AU')
),
lookup AS (
  SELECT alias, iso FROM alias
  UNION ALL SELECT lower(name), iso_code FROM countries
  UNION ALL SELECT lower(iso_code), iso_code FROM countries
),
phones AS (
  SELECT row_id, lower(btrim(country)) AS c, btrim(phone) AS ph,
         regexp_replace(regexp_replace(phone, '\D', '', 'g'), '^00', '') AS intl
  FROM signups_raw
)
SELECT p.row_id,
       COALESCE(l.iso, k.iso_code) AS country_iso
FROM phones AS p
LEFT JOIN lookup AS l ON l.alias = p.c
LEFT JOIN countries AS k ON l.iso IS NULL
                        AND p.ph ~ '^(\+|00)'
                        AND k.dialing_code <> '1'
                        AND p.intl LIKE k.dialing_code || '%';

-- LEFT JOIN of signups_raw and digits, A CTE
WITH digits AS (
  SELECT row_id, phone AS raw_phone,
         regexp_replace(phone, '\D', '', 'g') AS d
  FROM signups_raw
)
SELECT g.row_id,
       '[' || g.raw_phone || ']' AS before,
       f.country_iso AS iso,
       CASE WHEN length(g.d) >= c.national_number_length
            THEN '+' || c.dialing_code || right(g.d, c.national_number_length)
       END AS after
FROM digits AS g
JOIN country_fix AS f USING (row_id)
LEFT JOIN countries AS c ON c.iso_code = f.country_iso
WHERE g.row_id IN (12, 41, 48, 57, 59, 83, 86)
ORDER BY g.row_id;

-- Join signups_raw and country_fix and phone, UNION ALL of two queries
SELECT 'names: spaces trimmed' AS rule, count(*) AS values_fixed
FROM signups_raw WHERE full_name <> btrim(regexp_replace(full_name, '\s+', ' ', 'g'))
UNION ALL SELECT 'names: Last, First flipped', count(*)
FROM signups_raw WHERE full_name LIKE '%,%'
UNION ALL SELECT 'emails: capitals lowered', count(*)
FROM signups_raw WHERE email <> lower(email)
UNION ALL SELECT 'emails: blank turned into NULL', count(*)
FROM signups_raw WHERE lower(btrim(email)) IN ('', 'n/a', 'null', '-', 'none')
UNION ALL SELECT 'emails: typo domain fixed', count(*)
FROM signups_raw WHERE lower(btrim(email)) ~ '(gmial|gmal|gamil|hotmial|hotmai|yahooo|yaho|outlok|outloo|iclod)\.|\.(con|ukk)$|gmail\.co$'
UNION ALL SELECT 'emails: missing @ repaired', count(*)
FROM signups_raw WHERE lower(btrim(email)) NOT LIKE '%@%' AND lower(btrim(email)) NOT IN ('', 'n/a', 'null', '-', 'none')
UNION ALL SELECT 'countries: spelling mapped', count(*)
FROM signups_raw JOIN country_fix USING (row_id) WHERE country <> country_iso AND lower(btrim(country)) NOT IN ('', 'n/a', 'null', '-', 'none')
UNION ALL SELECT 'countries: found from phone', count(*)
FROM signups_raw JOIN country_fix USING (row_id) WHERE lower(btrim(country)) IN ('', 'n/a', 'null', '-', 'none') AND country_iso IS NOT NULL
UNION ALL SELECT 'phones: not in plus format', count(*)
FROM signups_raw WHERE phone !~ '^\+[0-9]{11,13}$' AND lower(btrim(phone)) NOT IN ('', 'n/a', 'null', '-', 'none')
UNION ALL SELECT 'phones: too short, set to NULL', count(*)
FROM signups_raw WHERE length(regexp_replace(phone, '\D', '', 'g')) BETWEEN 1 AND 8
ORDER BY 2 DESC;

-- Query signups_raw
SELECT row_id,
       full_name,
       lower(btrim(email)) AS email,
       right(regexp_replace(phone, '\D', '', 'g'), 9) AS last_nine
FROM signups_raw
WHERE row_id IN (344, 485)
ORDER BY row_id;
