-- SQL for Everyone: From Zero to Confident
-- Project: Messy Data Rescue
-- Lesson: Rescue: Remove the Duplicates
-- Database: charityrun (setup: 00_setup/charityrun-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/rescue-remove-the-duplicates/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
CREATE VIEW signups_clean AS
WITH w_alias(alias, iso) AS (VALUES ('uk','GB'),('u.k.','GB'),('u.k','GB'),('united kingdom','GB'),('great britain','GB'),('gb','GB'),('england','GB'),('scotland','GB'),('wales','GB'),('britain','GB'),
  ('northern ireland','GB'),('untied kingdom','GB'),('ireland','IE'),('republic of ireland','IE'),('eire','IE'),('éire','IE'),('ie','IE'),('usa','US'),('u.s.','US'),('united states','US'),('us','US'),
  ('u.s.a.','US'),('united states of america','US'),('america','US'),('unted states','US'),('germany','DE'),('deutschland','DE'),('de','DE'),('france','FR'),('fr','FR'),('canada','CA'),('ca','CA'),
  ('australia','AU'),('aus','AU'),('au','AU'),('spain','ES'),('españa','ES'),('es','ES'),('netherlands','NL'),('the netherlands','NL'),('holland','NL'),('nl','NL'),('italy','IT'),('italia','IT'),('it','IT'),
  ('india','IN'),('in','IN'),('poland','PL'),('polska','PL'),('sweden','SE'),('sverige','SE'),('new zealand','NZ'),('nz','NZ')),
w_parsed AS (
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
JOIN s3 USING (row_id) JOIN dobs3 USING (row_id) JOIN names2 USING (row_id) JOIN mails3 USING (row_id) JOIN ctry USING (row_id)),
w_rows AS (
SELECT p.*,
  COALESCE(a.iso, inf.iso_code) AS country_iso,
  CASE WHEN COALESCE(a.iso, inf.iso_code) IS NOT NULL AND length(p.pd) >= c.national_number_length
       THEN '+' || c.dialing_code || right(p.pd, c.national_number_length) END AS phone_e164
FROM (SELECT w.*, regexp_replace(w.pd, '^00', '') AS pd_intl FROM w_parsed w) p
JOIN (SELECT row_id
        FROM signups_raw) r USING (row_id)
LEFT JOIN w_alias a ON a.alias = lower(p.c0)
LEFT JOIN LATERAL (SELECT iso_code FROM countries c2
                   WHERE a.iso IS NULL AND p.phone_t ~ '^(\+|00)' AND c2.dialing_code <> '1' AND p.pd_intl LIKE c2.dialing_code || '%'
                   ORDER BY length(c2.dialing_code) DESC LIMIT 1) inf ON true
LEFT JOIN countries c ON c.iso_code = COALESCE(a.iso, inf.iso_code)),
w_rows2 AS (
SELECT w.*, s.is_test, s.age_t, s.dist_t, s.ts_t, s.don_t, s.cmt_t,
  translate(lower(w.last_raw), 'áàâäãåéèêëíìîïóòôöõøúùûüýÿñçšžłř', 'aaaaaaeeeeiiiioooooouuuuyyncszlr') AS last_norm,
  left(translate(lower(w.first_raw), 'áàâäãåéèêëíìîïóòôöõøúùûüýÿñçšžłř', 'aaaaaaeeeeiiiioooooouuuuyyncszlr'), 1) AS first_initial
FROM w_rows w
JOIN (SELECT row_id,
        (lower(btrim(full_name)) IN ('test test','asdf asdf','asdfgh','test user','test','xxx xxx','qwerty','mickey mouse')) AS is_test,
        btrim(age) AS age_t, lower(btrim(distance_choice)) AS dist_t, lower(btrim(tshirt_size)) AS ts_t, btrim(donation_amount) AS don_t, btrim(comments) AS cmt_t
      FROM signups_raw) s USING (row_id))
SELECT row_id,
  initcap(lower(first_raw)) AS first_name, initcap(lower(last_raw)) AS last_name,
  email_clean AS email, phone_e164 AS phone, pd AS phone_digits, country_iso,
  CASE WHEN dob_date IS NOT NULL AND date_part('year', age(DATE '2025-09-14', dob_date)) BETWEEN 12 AND 90 THEN dob_date END AS birth_date,
  CASE WHEN dob_date IS NOT NULL AND date_part('year', age(DATE '2025-09-14', dob_date)) BETWEEN 12 AND 90 THEN date_part('year', age(DATE '2025-09-14', dob_date))::int
       WHEN age_t ~ '^\d{1,3}(\.\d)? ?(yrs|years old|yo)?$' AND substring(age_t from '^(\d+)')::int BETWEEN 12 AND 90 THEN substring(age_t from '^(\d+)')::int END AS age_at_event,
  CASE WHEN dist_t ~ '^2 ?(k|km)$|^(family )?fun run$|^2k fun run$' THEN '2K'
       WHEN dist_t ~ '^5 ?(k|km|kilometres|k run)$|^5000m$' THEN '5K'
       WHEN dist_t ~ '^10 ?(k|km|kilometres|k run)$' THEN '10K'
       WHEN dist_t ~ '^half$|^half[ -]marathon$|^21\.1( ?km)?$|^21k$|^13\.1 miles$|^1/2 marathon$|^hm$' THEN 'HALF' END AS distance_code,
  CASE WHEN ts_t IN ('s','sm','sml','small') THEN 'S' WHEN ts_t IN ('m','med','medium') THEN 'M' WHEN ts_t IN ('l','lrg','large') THEN 'L'
       WHEN ts_t IN ('xl','x-large','extra large') THEN 'XL' WHEN ts_t IN ('xxl','2xl','xx-large') THEN 'XXL' WHEN ts_t IN ('xs','x-small') THEN 'XS' END AS tshirt_size,
  CASE WHEN submitted_date BETWEEN '2025-01-06' AND '2025-09-10' THEN submitted_date END AS submitted_ts,
  CASE WHEN don_t ~ '^(£|\$|€|GBP |USD |EUR )? ?\d[\d,]*(\.\d+)?( ?(GBP|USD|EUR|pounds))?$'
        AND replace(substring(don_t from '(\d[\d,]*(?:\.\d+)?)'), ',', '')::numeric BETWEEN 1 AND 10000
       THEN replace(substring(don_t from '(\d[\d,]*(?:\.\d+)?)'), ',', '')::numeric END AS amount,
  CASE WHEN don_t ~ '^(£|\$|€|GBP |USD |EUR )? ?\d[\d,]*(\.\d+)?( ?(GBP|USD|EUR|pounds))?$'
        AND replace(substring(don_t from '(\d[\d,]*(?:\.\d+)?)'), ',', '')::numeric BETWEEN 1 AND 10000
       THEN CASE WHEN don_t ~ '\$|USD' THEN 'USD' WHEN don_t ~ '€|EUR' THEN 'EUR' ELSE 'GBP' END END AS currency,
  CASE WHEN cmt_t IN ('', 'N/A', 'null', '-', 'n/a', 'NULL', 'none') THEN NULL ELSE cmt_t END AS notes
FROM w_rows2;

-- Group signups_raw
SELECT lower(btrim(full_name)) AS name, count(*) AS submissions
FROM signups_raw
WHERE lower(btrim(full_name)) IN ('test test', 'test', 'test user', 'asdf asdf',
                                  'asdfgh', 'xxx xxx', 'qwerty', 'mickey mouse')
GROUP BY lower(btrim(full_name))
ORDER BY submissions DESC, name;

-- Create the view signup_keys
CREATE VIEW signup_keys AS
SELECT c.row_id,
       lower(btrim(r.full_name)) IN ('test test', 'test', 'test user', 'asdf asdf',
                                     'asdfgh', 'xxx xxx', 'qwerty', 'mickey mouse') AS is_test,
       translate(lower(c.last_name || '|' || left(c.first_name, 1)),
                 'áàâäãåéèêëíìîïóòôöõøúùûüýÿñçšžłř',
                 'aaaaaaeeeeiiiioooooouuuuyyncszlr')
         || '|' || COALESCE(c.email, 'ph' || right(c.phone_digits, 9)) AS person_key
FROM signups_clean AS c
JOIN signups_raw AS r USING (row_id);

-- A subquery on signup_keys
SELECT submissions, count(*) AS people
FROM (SELECT person_key, count(*) AS submissions
      FROM signup_keys
      WHERE NOT is_test
      GROUP BY person_key
      HAVING count(*) > 1) AS dup_groups
GROUP BY submissions
ORDER BY submissions;

-- Window function row_number, Join signup_keys and signups_clean
SELECT c.row_id, c.first_name, c.last_name, c.distance_code,
       row_number() OVER (PARTITION BY k.person_key
                          ORDER BY c.row_id DESC) AS rn
FROM signup_keys AS k
JOIN signups_clean AS c USING (row_id)
WHERE k.person_key = 'dubois|n|nicholasdubois@gmail.com'
ORDER BY rn;

-- Create the table removed_rows from a query
CREATE TABLE removed_rows AS
WITH ranked AS (
  SELECT row_id, person_key,
         row_number() OVER (PARTITION BY person_key
                            ORDER BY row_id DESC) AS rn
  FROM signup_keys
  WHERE NOT is_test
)
SELECT d.row_id, 'duplicate submission' AS reason, s.row_id AS survivor_row_id
FROM ranked AS d
JOIN ranked AS s ON s.person_key = d.person_key AND s.rn = 1
WHERE d.rn > 1
UNION ALL
SELECT row_id, 'test row', NULL
FROM signup_keys
WHERE is_test;

-- UNION ALL of two queries
SELECT reason, count(*) AS submissions
FROM removed_rows
GROUP BY reason
UNION ALL
SELECT 'kept as a person', count(*)
FROM signup_keys
WHERE row_id NOT IN (SELECT row_id FROM removed_rows)
ORDER BY submissions DESC;
