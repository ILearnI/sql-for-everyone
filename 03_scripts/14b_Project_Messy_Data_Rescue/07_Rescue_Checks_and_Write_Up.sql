-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: Checks and Write-Up
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-checks-and-write-up/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
-- Reference solution for Project A1 "Messy Data Rescue" (charityrun). Plain PostgreSQL, chapters 1-14 tools only.
-- Run on a fresh charityrun database. It builds work tables (w_*), then the clean tables people, registrations, donations (+ audit tables).
-- Expected results are in projects/DATASET_charityrun.md.

-- 1. Parse every raw row (one output row per raw row) ---------------------------------------------------
CREATE TABLE w_parsed AS
WITH s1 AS (   -- split the submission date into y, m, d text according to its format
  SELECT row_id, btrim(submitted_at) AS t,
    CASE
      WHEN btrim(submitted_at) ~ '^\d{4}-\d{2}-\d{2}'          THEN ARRAY[substring(btrim(submitted_at) from '^(\d{4})'), substring(btrim(submitted_at) from '^\d{4}-(\d{2})'), substring(btrim(submitted_at) from '^\d{4}-\d{2}-(\d{2})')]
      WHEN btrim(submitted_at) ~ '^\d{1,2}/\d{1,2}/\d{4}'      THEN ARRAY[substring(btrim(submitted_at) from '^\d{1,2}/\d{1,2}/(\d{4})'), substring(btrim(submitted_at) from '^\d{1,2}/(\d{1,2})/'), substring(btrim(submitted_at) from '^(\d{1,2})/')]
      WHEN btrim(submitted_at) ~ '^\d{2}-\d{2}-\d{2}$'         THEN ARRAY['20' || substring(btrim(submitted_at) from '(\d{2})$'), substring(btrim(submitted_at) from '^(\d{2})'), substring(btrim(submitted_at) from '^\d{2}-(\d{2})')]
      WHEN btrim(submitted_at) ~ '^\d{1,2} [A-Za-z]+ \d{4}$'   THEN ARRAY[substring(btrim(submitted_at) from '(\d{4})$'), (position(lower(substring(btrim(submitted_at) from '^\d{1,2} ([A-Za-z]{3})')) in 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, substring(btrim(submitted_at) from '^(\d{1,2})')]
      WHEN btrim(submitted_at) ~ '^[A-Za-z]{3} \d{1,2}, \d{4}$' THEN ARRAY[substring(btrim(submitted_at) from '(\d{4})$'), (position(lower(substring(btrim(submitted_at) from '^([A-Za-z]{3})')) in 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, substring(btrim(submitted_at) from '^[A-Za-z]{3} (\d{1,2}),')]
    END AS ymd
  FROM signups_raw
), s2 AS (
  SELECT row_id, ymd[1]::int AS y, ymd[2]::int AS m, ymd[3]::int AS d FROM s1
), s3 AS (
  SELECT row_id,
    CASE WHEN y BETWEEN 1900 AND 2100 AND m BETWEEN 1 AND 12
              AND d BETWEEN 1 AND extract(day FROM (make_date(CASE WHEN y BETWEEN 1900 AND 2100 THEN y END, CASE WHEN m BETWEEN 1 AND 12 THEN m END, 1) + interval '1 month - 1 day'))
         THEN make_date(y, m, d) END AS submitted_date
  FROM s2
), dobs AS (   -- same idea for dob: ISO, DD/MM/YYYY, 'D Month YYYY', MM-DD-YY (yy <= 13 means 20yy), YYYY/MM/DD
  SELECT row_id, btrim(dob) AS t,
    CASE
      WHEN btrim(dob) ~ '^\d{4}-\d{2}-\d{2}$'         THEN ARRAY[substring(btrim(dob) from '^(\d{4})'), substring(btrim(dob) from '^\d{4}-(\d{2})'), substring(btrim(dob) from '(\d{2})$')]
      WHEN btrim(dob) ~ '^\d{4}/\d{2}/\d{2}$'         THEN ARRAY[substring(btrim(dob) from '^(\d{4})'), substring(btrim(dob) from '^\d{4}/(\d{2})'), substring(btrim(dob) from '(\d{2})$')]
      WHEN btrim(dob) ~ '^\d{1,2}/\d{1,2}/\d{4}$'     THEN ARRAY[substring(btrim(dob) from '(\d{4})$'), substring(btrim(dob) from '^\d{1,2}/(\d{1,2})/'), substring(btrim(dob) from '^(\d{1,2})/')]
      WHEN btrim(dob) ~ '^\d{2}-\d{2}-\d{2}$'         THEN ARRAY[(CASE WHEN substring(btrim(dob) from '(\d{2})$')::int <= 13 THEN '20' ELSE '19' END) || substring(btrim(dob) from '(\d{2})$'), substring(btrim(dob) from '^(\d{2})'), substring(btrim(dob) from '^\d{2}-(\d{2})')]
      WHEN btrim(dob) ~ '^\d{1,2} [A-Za-z]+ \d{4}$'   THEN ARRAY[substring(btrim(dob) from '(\d{4})$'), (position(lower(substring(btrim(dob) from '^\d{1,2} ([A-Za-z]{3})')) in 'janfebmaraprmayjunjulaugsepoctnovdec') / 3 + 1)::text, substring(btrim(dob) from '^(\d{1,2})')]
    END AS ymd
  FROM signups_raw
), dobs2 AS (
  SELECT row_id, ymd[1]::int AS y, ymd[2]::int AS m, ymd[3]::int AS d FROM dobs
), dobs3 AS (
  SELECT row_id,
    CASE WHEN y BETWEEN 1900 AND 2100 AND m BETWEEN 1 AND 12
              AND d BETWEEN 1 AND extract(day FROM (make_date(CASE WHEN y BETWEEN 1900 AND 2100 THEN y END, CASE WHEN m BETWEEN 1 AND 12 THEN m END, 1) + interval '1 month - 1 day'))
         THEN make_date(y, m, d) END AS dob_date
  FROM dobs2
), names AS (
  SELECT row_id, btrim(regexp_replace(full_name, '\s+', ' ', 'g')) AS n FROM signups_raw
), names2 AS (
  SELECT row_id,
    CASE WHEN n LIKE '%,%' THEN btrim(split_part(n, ',', 2)) ELSE split_part(n, ' ', 1) END AS first_raw,
    CASE WHEN n LIKE '%,%' THEN btrim(split_part(n, ',', 1)) ELSE btrim(substring(n from position(' ' in n) + 1)) END AS last_raw
  FROM names
), mails AS (
  SELECT row_id, lower(btrim(email)) AS e0 FROM signups_raw
), mails2 AS (
  SELECT row_id,
    CASE WHEN e0 IN ('', 'n/a', 'null', '-', 'none') THEN NULL
         WHEN e0 NOT LIKE '%@%' THEN regexp_replace(e0, '(gmail\.com|hotmail\.com|outlook\.com|yahoo\.com|icloud\.com)$', '@\1')
         ELSE e0 END AS e1
  FROM mails
), mails3 AS (
  SELECT row_id,
    CASE WHEN e1 LIKE '%@%' THEN split_part(e1, '@', 1) || '@' || COALESCE(f.good, split_part(e1, '@', 2)) ELSE e1 END AS e2
  FROM mails2 LEFT JOIN (VALUES ('gmial.com','gmail.com'),('gmal.com','gmail.com'),('gmail.con','gmail.com'),('gamil.com','gmail.com'),('gmail.co','gmail.com'),
        ('hotmial.com','hotmail.com'),('hotmai.com','hotmail.com'),('hotmail.con','hotmail.com'),('yahooo.com','yahoo.com'),('yaho.com','yahoo.com'),
        ('outlok.com','outlook.com'),('outloo.com','outlook.com'),('hotmail.co.ukk','hotmail.co.uk'),('hotmial.co.uk','hotmail.co.uk'),('yahoo.co.ukk','yahoo.co.uk'),
        ('yahooo.co.uk','yahoo.co.uk'),('iclod.com','icloud.com'),('icloud.con','icloud.com')) AS f(bad, good) ON f.bad = split_part(e1, '@', 2)
), ctry AS (
  SELECT row_id, btrim(country) AS c0, regexp_replace(phone, '\D', '', 'g') AS pd, btrim(phone) AS phone_t FROM signups_raw
)
SELECT r.row_id,
  s3.submitted_date,
  dobs3.dob_date,
  names2.first_raw, names2.last_raw,
  CASE WHEN mails3.e2 ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$' THEN mails3.e2 END AS email_clean,
  ctry.pd, ctry.phone_t, ctry.c0
FROM signups_raw r
JOIN s3 USING (row_id) JOIN dobs3 USING (row_id) JOIN names2 USING (row_id) JOIN mails3 USING (row_id) JOIN ctry USING (row_id);

-- 2. Country, phone, other columns ------------------------------------------------------------------
CREATE TABLE w_alias (alias text PRIMARY KEY, iso char(2));
INSERT INTO w_alias VALUES ('uk','GB'),('u.k.','GB'),('u.k','GB'),('united kingdom','GB'),('great britain','GB'),('gb','GB'),('england','GB'),('scotland','GB'),('wales','GB'),('britain','GB'),
  ('northern ireland','GB'),('untied kingdom','GB'),('ireland','IE'),('republic of ireland','IE'),('eire','IE'),('éire','IE'),('ie','IE'),('usa','US'),('u.s.','US'),('united states','US'),('us','US'),
  ('u.s.a.','US'),('united states of america','US'),('america','US'),('unted states','US'),('germany','DE'),('deutschland','DE'),('de','DE'),('france','FR'),('fr','FR'),('canada','CA'),('ca','CA'),
  ('australia','AU'),('aus','AU'),('au','AU'),('spain','ES'),('españa','ES'),('es','ES'),('netherlands','NL'),('the netherlands','NL'),('holland','NL'),('nl','NL'),('italy','IT'),('italia','IT'),('it','IT'),
  ('india','IN'),('in','IN'),('poland','PL'),('polska','PL'),('sweden','SE'),('sverige','SE'),('new zealand','NZ'),('nz','NZ');

CREATE TABLE w_rows AS
SELECT p.*, r.signup_flag,
  COALESCE(a.iso, inf.iso_code) AS country_iso,
  CASE WHEN COALESCE(a.iso, inf.iso_code) IS NOT NULL AND length(p.pd) >= c.national_number_length
       THEN '+' || c.dialing_code || right(p.pd, c.national_number_length) END AS phone_e164
FROM (SELECT w.*, regexp_replace(w.pd, '^00', '') AS pd_intl FROM w_parsed w) p
JOIN (SELECT row_id,
        (lower(btrim(full_name)) IN ('test test','asdf asdf','asdfgh','test user','test','xxx xxx','qwerty','mickey mouse')) AS is_test,
        'x' AS signup_flag FROM signups_raw) r USING (row_id)
LEFT JOIN w_alias a ON a.alias = lower(p.c0)
LEFT JOIN LATERAL (SELECT iso_code FROM countries c2
                   WHERE a.iso IS NULL AND p.phone_t ~ '^(\+|00)' AND c2.dialing_code <> '1' AND p.pd_intl LIKE c2.dialing_code || '%'
                   ORDER BY length(c2.dialing_code) DESC LIMIT 1) inf ON true
LEFT JOIN countries c ON c.iso_code = COALESCE(a.iso, inf.iso_code);
ALTER TABLE w_rows DROP COLUMN signup_flag;

CREATE TABLE w_rows2 AS
SELECT w.*, s.is_test, s.age_t, s.dist_t, s.ts_t, s.don_t, s.cmt_t,
  translate(lower(w.last_raw), 'áàâäãåéèêëíìîïóòôöõøúùûüýÿñçšžłř', 'aaaaaaeeeeiiiioooooouuuuyyncszlr') AS last_norm,
  left(translate(lower(w.first_raw), 'áàâäãåéèêëíìîïóòôöõøúùûüýÿñçšžłř', 'aaaaaaeeeeiiiioooooouuuuyyncszlr'), 1) AS first_initial
FROM w_rows w
JOIN (SELECT row_id,
        (lower(btrim(full_name)) IN ('test test','asdf asdf','asdfgh','test user','test','xxx xxx','qwerty','mickey mouse')) AS is_test,
        btrim(age) AS age_t, lower(btrim(distance_choice)) AS dist_t, lower(btrim(tshirt_size)) AS ts_t, btrim(donation_amount) AS don_t, btrim(comments) AS cmt_t
      FROM signups_raw) s USING (row_id);

-- 3. Duplicates: same last name + first initial + (email, or the last 9 phone digits when there is no email) -----------
CREATE TABLE w_ranked AS
SELECT *, COALESCE(email_clean, 'ph' || right(pd, 9)) AS contact_key,
  row_number() OVER (PARTITION BY last_norm, first_initial, COALESCE(email_clean, 'ph' || right(pd, 9)) ORDER BY row_id DESC) AS rn
FROM w_rows2 WHERE NOT is_test;

CREATE TABLE removed_rows AS     -- the audit: every raw row that is not a survivor, with the reason
SELECT row_id, 'test row' AS reason, NULL::int AS survivor_row_id FROM w_rows2 WHERE is_test
UNION ALL
SELECT d.row_id, 'duplicate submission', s.row_id
FROM w_ranked d JOIN w_ranked s ON s.last_norm = d.last_norm AND s.first_initial = d.first_initial AND s.contact_key = d.contact_key AND s.rn = 1
WHERE d.rn > 1;

-- 4. Clean tables -----------------------------------------------------------------------------------
CREATE TABLE people (
  person_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  first_name text NOT NULL, last_name text NOT NULL,
  email text CHECK (email ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
  phone text CHECK (phone ~ '^\+[0-9]{10,14}$'),
  country_iso char(2) REFERENCES countries(iso_code),
  birth_date date CHECK (birth_date BETWEEN '1930-01-01' AND '2013-09-14'),
  age_at_event integer CHECK (age_at_event BETWEEN 12 AND 90),
  source_row_id integer NOT NULL UNIQUE,                       -- the surviving raw row
  UNIQUE (email, first_name, last_name));                      -- email alone is NOT unique: 60 families share one
CREATE TABLE registrations (
  registration_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  person_id integer NOT NULL UNIQUE REFERENCES people,
  distance_code text REFERENCES distance_options(distance_code),
  tshirt_size text CHECK (tshirt_size IN ('XS','S','M','L','XL','XXL')),
  registered_on date CHECK (registered_on BETWEEN '2025-01-06' AND '2025-09-10'),
  notes text);
CREATE TABLE donations (
  donation_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  person_id integer NOT NULL REFERENCES people,
  amount numeric(10,2) NOT NULL CHECK (amount BETWEEN 1 AND 10000),
  currency char(3) NOT NULL CHECK (currency IN ('GBP','USD','EUR')));

INSERT INTO people (first_name, last_name, email, phone, country_iso, birth_date, age_at_event, source_row_id)
SELECT initcap(lower(first_raw)), initcap(lower(last_raw)), email_clean, phone_e164, country_iso,
  CASE WHEN dob_date IS NOT NULL AND date_part('year', age(DATE '2025-09-14', dob_date)) BETWEEN 12 AND 90 THEN dob_date END,
  CASE WHEN dob_date IS NOT NULL AND date_part('year', age(DATE '2025-09-14', dob_date)) BETWEEN 12 AND 90 THEN date_part('year', age(DATE '2025-09-14', dob_date))::int
       WHEN age_t ~ '^\d{1,3}(\.\d)? ?(yrs|years old|yo)?$' AND substring(age_t from '^(\d+)')::int BETWEEN 12 AND 90 THEN substring(age_t from '^(\d+)')::int END,
  row_id
FROM w_ranked WHERE rn = 1 ORDER BY row_id;

INSERT INTO registrations (person_id, distance_code, tshirt_size, registered_on, notes)
SELECT p.person_id,
  CASE WHEN dist_t ~ '^2 ?(k|km)$|^(family )?fun run$|^2k fun run$' THEN '2K'
       WHEN dist_t ~ '^5 ?(k|km|kilometres|k run)$|^5000m$' THEN '5K'
       WHEN dist_t ~ '^10 ?(k|km|kilometres|k run)$' THEN '10K'
       WHEN dist_t ~ '^half$|^half[ -]marathon$|^21\.1( ?km)?$|^21k$|^13\.1 miles$|^1/2 marathon$|^hm$' THEN 'HALF' END,
  CASE WHEN ts_t IN ('s','sm','sml','small') THEN 'S' WHEN ts_t IN ('m','med','medium') THEN 'M' WHEN ts_t IN ('l','lrg','large') THEN 'L'
       WHEN ts_t IN ('xl','x-large','extra large') THEN 'XL' WHEN ts_t IN ('xxl','2xl','xx-large') THEN 'XXL' WHEN ts_t IN ('xs','x-small') THEN 'XS' END,
  CASE WHEN submitted_date BETWEEN '2025-01-06' AND '2025-09-10' THEN submitted_date END,
  CASE WHEN cmt_t IN ('', 'N/A', 'null', '-', 'n/a', 'NULL', 'none') THEN NULL ELSE cmt_t END
FROM people p JOIN w_ranked w ON w.row_id = p.source_row_id ORDER BY p.person_id;

INSERT INTO donations (person_id, amount, currency)
SELECT p.person_id, replace(substring(don_t from '(\d[\d,]*(?:\.\d+)?)'), ',', '')::numeric,
  CASE WHEN don_t ~ '\$|USD' THEN 'USD' WHEN don_t ~ '€|EUR' THEN 'EUR' ELSE 'GBP' END
FROM people p JOIN w_ranked w ON w.row_id = p.source_row_id
WHERE don_t ~ '^(£|\$|€|GBP |USD |EUR )? ?\d[\d,]*(\.\d+)?( ?(GBP|USD|EUR|pounds))?$'
  AND replace(substring(don_t from '(\d[\d,]*(?:\.\d+)?)'), ',', '')::numeric BETWEEN 1 AND 10000
ORDER BY p.person_id;

-- A query with NOT EXISTS
SELECT (SELECT COUNT(*) FROM signups_raw) AS raw_rows,
       (SELECT COUNT(*) FROM people) AS people,
       (SELECT COUNT(*) FROM removed_rows) AS removed,
       (SELECT COUNT(*) FROM signups_raw r
        WHERE NOT EXISTS (SELECT 1 FROM people p WHERE p.source_row_id = r.row_id)
          AND NOT EXISTS (SELECT 1 FROM removed_rows x WHERE x.row_id = r.row_id)) AS unaccounted;

-- UNION ALL of two queries
SELECT 'distinct emails' AS check_name,
       (SELECT COUNT(DISTINCT email) FROM signups_raw) AS before,
       (SELECT COUNT(DISTINCT email) FROM people) AS after
UNION ALL
SELECT 'country spellings',
       (SELECT COUNT(DISTINCT country) FROM signups_raw),
       (SELECT COUNT(DISTINCT country_iso) FROM people)
UNION ALL
SELECT 'phone shapes',
       (SELECT COUNT(DISTINCT regexp_replace(phone, '\d', '9', 'g')) FROM signups_raw),
       (SELECT COUNT(DISTINCT regexp_replace(phone, '\d', '9', 'g')) FROM people)
UNION ALL
SELECT 'missing country, %',
       (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE lower(btrim(country)) IN ('', 'n/a', 'null', '-', 'none')) / COUNT(*), 1)
        FROM signups_raw),
       (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE country_iso IS NULL) / COUNT(*), 1)
        FROM people)
UNION ALL
SELECT 'missing phone, %',
       (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE lower(btrim(phone)) IN ('', 'n/a', 'null', '-', 'none')) / COUNT(*), 1)
        FROM signups_raw),
       (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE phone IS NULL) / COUNT(*), 1)
        FROM people);

-- Insert rows into people: fails on purpose
INSERT INTO people (first_name, last_name, email, source_row_id)
VALUES ('Test', 'Person', 'not-an-email', 99999);
