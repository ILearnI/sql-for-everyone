-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Cleaned Customers
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-cleaned-customers/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
-- Reference warehouse build for the Showtime dataset (Project A3). Runs on sql-course/showtime:base in about a second.
-- Layers: raw (as-is copy) -> clean (typed, standardised, de-duplicated, rejects kept) -> dw (star schema).
-- The expected counts in projects/DATASET_showtime.md were produced by exactly this script.

DROP SCHEMA IF EXISTS raw, clean, dw CASCADE;
CREATE SCHEMA raw; CREATE SCHEMA clean; CREATE SCHEMA dw;

-- ============================================================ RAW: copies with a load timestamp
CREATE TABLE raw.customers AS SELECT *, now() AS loaded_at FROM crm.customers;
CREATE TABLE raw.venues    AS SELECT *, now() AS loaded_at FROM ticketing.venues;
CREATE TABLE raw.events    AS SELECT *, now() AS loaded_at FROM ticketing.events;
CREATE TABLE raw.orders    AS SELECT *, now() AS loaded_at FROM ticketing.orders;
CREATE TABLE raw.tickets   AS SELECT *, now() AS loaded_at FROM ticketing.tickets;

-- Create the table clean from a query
CREATE TABLE clean.city_map AS
SELECT * FROM (VALUES
  ('london', 'London', 'United Kingdom'), ('londen', 'London', 'United Kingdom'),
  ('manchester', 'Manchester', 'United Kingdom'), ('manchestr', 'Manchester', 'United Kingdom'),
  ('dublin', 'Dublin', 'Ireland'), ('baile atha cliath', 'Dublin', 'Ireland'),
  ('berlin', 'Berlin', 'Germany'), ('munich', 'Munich', 'Germany'),
  ('münchen', 'Munich', 'Germany'), ('muenchen', 'Munich', 'Germany'),
  ('paris', 'Paris', 'France'), ('lyon', 'Lyon', 'France'),
  ('madrid', 'Madrid', 'Spain'), ('barcelona', 'Barcelona', 'Spain'), ('barna', 'Barcelona', 'Spain'),
  ('amsterdam', 'Amsterdam', 'Netherlands'), ('a''dam', 'Amsterdam', 'Netherlands'),
  ('milan', 'Milan', 'Italy'), ('milano', 'Milan', 'Italy')
) AS v(variant, city, country);

-- Create the table clean from a query
CREATE TABLE clean.country_map AS
SELECT * FROM (VALUES
  ('united kingdom', 'United Kingdom'), ('uk', 'United Kingdom'), ('u.k.', 'United Kingdom'),
  ('gb', 'United Kingdom'), ('great britain', 'United Kingdom'),
  ('ireland', 'Ireland'), ('ie', 'Ireland'), ('eire', 'Ireland'),
  ('germany', 'Germany'), ('de', 'Germany'), ('deutschland', 'Germany'),
  ('france', 'France'), ('fr', 'France'),
  ('spain', 'Spain'), ('es', 'Spain'), ('españa', 'Spain'),
  ('netherlands', 'Netherlands'), ('the netherlands', 'Netherlands'), ('nl', 'Netherlands'), ('holland', 'Netherlands'),
  ('italy', 'Italy'), ('it', 'Italy'), ('italia', 'Italy')
) AS v(variant, country);

-- Create the function clean
CREATE FUNCTION clean.parse_date(t text) RETURNS date
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN t ~ '^\d{4}-\d{2}-\d{2}' THEN substr(t, 1, 10)::date
    WHEN t ~ '^\d{2}/\d{2}/\d{4}' THEN to_date(substr(t, 1, 10), 'DD/MM/YYYY')
    WHEN t ~ '^[A-Za-z]{3} \d{1,2}, \d{4}$' THEN to_date(t, 'Mon DD, YYYY')
    WHEN t ~ '^\d{2} [A-Za-z]{3} \d{4}$' THEN to_date(t, 'DD Mon YYYY')
  END
$$;

-- LEFT JOIN of raw and clean
SELECT r.crm_id,
       '[' || r.full_name || ']' AS raw_name,
       initcap(regexp_replace(trim(r.full_name), '\s+', ' ', 'g')) AS name,
       r.city AS raw_city, cm.city,
       r.birthday AS raw_birthday, clean.parse_date(r.birthday) AS birthday
FROM raw.customers AS r
LEFT JOIN clean.city_map AS cm ON cm.variant = lower(trim(r.city))
WHERE r.crm_id IN ('CRM-000088', 'CRM-000108', 'CRM-000112', 'CRM-000126', 'CRM-000283')
ORDER BY r.crm_id;

-- Create the table clean from a query
CREATE TABLE clean.customer_std AS
SELECT r.crm_id,
       lower(regexp_replace(trim(r.full_name), '\s+', ' ', 'g'))   AS name_key,
       initcap(regexp_replace(trim(r.full_name), '\s+', ' ', 'g')) AS full_name,
       nullif(lower(trim(r.email)), '')                            AS email,
       nullif(regexp_replace(r.phone, '[^0-9+]', '', 'g'), '')     AS phone,
       clean.parse_date(r.birthday)                                AS birthday,
       clean.parse_date(r.signup_date)                             AS signup_date,
       cm.city                                                     AS city,
       coalesce(cm.country, ko.country)                            AS country,
       CASE lower(trim(r.marketing_opt_in))
            WHEN 'y' THEN true WHEN 'yes' THEN true
            WHEN 'n' THEN false WHEN 'no' THEN false END           AS marketing_opt_in
FROM raw.customers AS r
LEFT JOIN clean.city_map AS cm    ON cm.variant = nullif(lower(trim(r.city)), '')
LEFT JOIN clean.country_map AS ko ON ko.variant = nullif(lower(trim(r.country)), '');

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
-- Reference warehouse build for the Showtime dataset (Project A3). Runs on sql-course/showtime:base in about a second.
-- Layers: raw (as-is copy) -> clean (typed, standardised, de-duplicated, rejects kept) -> dw (star schema).
-- The expected counts in projects/DATASET_showtime.md were produced by exactly this script.

DROP SCHEMA IF EXISTS raw, clean, dw CASCADE;
CREATE SCHEMA raw; CREATE SCHEMA clean; CREATE SCHEMA dw;

-- ============================================================ RAW: copies with a load timestamp
CREATE TABLE raw.customers AS SELECT *, now() AS loaded_at FROM crm.customers;
CREATE TABLE raw.venues    AS SELECT *, now() AS loaded_at FROM ticketing.venues;
CREATE TABLE raw.events    AS SELECT *, now() AS loaded_at FROM ticketing.events;
CREATE TABLE raw.orders    AS SELECT *, now() AS loaded_at FROM ticketing.orders;
CREATE TABLE raw.tickets   AS SELECT *, now() AS loaded_at FROM ticketing.tickets;
CREATE TABLE clean.city_map AS
SELECT * FROM (VALUES
  ('london', 'London', 'United Kingdom'), ('londen', 'London', 'United Kingdom'),
  ('manchester', 'Manchester', 'United Kingdom'), ('manchestr', 'Manchester', 'United Kingdom'),
  ('dublin', 'Dublin', 'Ireland'), ('baile atha cliath', 'Dublin', 'Ireland'),
  ('berlin', 'Berlin', 'Germany'), ('munich', 'Munich', 'Germany'),
  ('münchen', 'Munich', 'Germany'), ('muenchen', 'Munich', 'Germany'),
  ('paris', 'Paris', 'France'), ('lyon', 'Lyon', 'France'),
  ('madrid', 'Madrid', 'Spain'), ('barcelona', 'Barcelona', 'Spain'), ('barna', 'Barcelona', 'Spain'),
  ('amsterdam', 'Amsterdam', 'Netherlands'), ('a''dam', 'Amsterdam', 'Netherlands'),
  ('milan', 'Milan', 'Italy'), ('milano', 'Milan', 'Italy')
) AS v(variant, city, country);
CREATE TABLE clean.country_map AS
SELECT * FROM (VALUES
  ('united kingdom', 'United Kingdom'), ('uk', 'United Kingdom'), ('u.k.', 'United Kingdom'),
  ('gb', 'United Kingdom'), ('great britain', 'United Kingdom'),
  ('ireland', 'Ireland'), ('ie', 'Ireland'), ('eire', 'Ireland'),
  ('germany', 'Germany'), ('de', 'Germany'), ('deutschland', 'Germany'),
  ('france', 'France'), ('fr', 'France'),
  ('spain', 'Spain'), ('es', 'Spain'), ('españa', 'Spain'),
  ('netherlands', 'Netherlands'), ('the netherlands', 'Netherlands'), ('nl', 'Netherlands'), ('holland', 'Netherlands'),
  ('italy', 'Italy'), ('it', 'Italy'), ('italia', 'Italy')
) AS v(variant, country);
CREATE FUNCTION clean.parse_date(t text) RETURNS date
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN t ~ '^\d{4}-\d{2}-\d{2}' THEN substr(t, 1, 10)::date
    WHEN t ~ '^\d{2}/\d{2}/\d{4}' THEN to_date(substr(t, 1, 10), 'DD/MM/YYYY')
    WHEN t ~ '^[A-Za-z]{3} \d{1,2}, \d{4}$' THEN to_date(t, 'Mon DD, YYYY')
    WHEN t ~ '^\d{2} [A-Za-z]{3} \d{4}$' THEN to_date(t, 'DD Mon YYYY')
  END
$$;
CREATE TABLE clean.customer_std AS
SELECT r.crm_id,
       lower(regexp_replace(trim(r.full_name), '\s+', ' ', 'g'))   AS name_key,
       initcap(regexp_replace(trim(r.full_name), '\s+', ' ', 'g')) AS full_name,
       nullif(lower(trim(r.email)), '')                            AS email,
       nullif(regexp_replace(r.phone, '[^0-9+]', '', 'g'), '')     AS phone,
       clean.parse_date(r.birthday)                                AS birthday,
       clean.parse_date(r.signup_date)                             AS signup_date,
       cm.city                                                     AS city,
       coalesce(cm.country, ko.country)                            AS country,
       CASE lower(trim(r.marketing_opt_in))
            WHEN 'y' THEN true WHEN 'yes' THEN true
            WHEN 'n' THEN false WHEN 'no' THEN false END           AS marketing_opt_in
FROM raw.customers AS r
LEFT JOIN clean.city_map AS cm    ON cm.variant = nullif(lower(trim(r.city)), '')
LEFT JOIN clean.country_map AS ko ON ko.variant = nullif(lower(trim(r.country)), '');

-- Group clean
SELECT email, string_agg(full_name, ' | ' ORDER BY crm_id) AS names,
       string_agg(crm_id, ', ' ORDER BY crm_id) AS ids
FROM clean.customer_std
WHERE email IS NOT NULL
GROUP BY email
HAVING count(*) > 1
ORDER BY min(crm_id)
LIMIT 4;

-- Group clean
SELECT name_key, birthday, string_agg(email, ' | ' ORDER BY crm_id) AS emails
FROM clean.customer_std
WHERE birthday IS NOT NULL
GROUP BY name_key, birthday
HAVING count(DISTINCT email) > 1
ORDER BY min(crm_id)
LIMIT 4;

-- Create the table clean from a query
CREATE TABLE clean.customer_rows AS
WITH step1 AS (
  SELECT *, min(crm_id) OVER (PARTITION BY coalesce(email, crm_id)) AS first_by_email
  FROM clean.customer_std
),
step2 AS (
  SELECT *, min(first_by_email) OVER (
           PARTITION BY CASE WHEN birthday IS NOT NULL
                             THEN name_key || '|' || birthday ELSE crm_id END) AS first_crm_id
  FROM step1
)
SELECT crm_id, dense_rank() OVER (ORDER BY first_crm_id) AS customer_key,
       first_by_email, first_crm_id,
       email, full_name, phone, birthday, signup_date, city, country, marketing_opt_in
FROM step2;

-- Create the table clean from a query
CREATE TABLE clean.customer_rejects AS
SELECT crm_id, first_crm_id AS survivor_crm_id,
       CASE WHEN crm_id <> first_by_email THEN 'same e-mail'
            ELSE 'same name and birthday' END AS reason
FROM clean.customer_rows
WHERE crm_id <> first_crm_id;

-- Group clean
SELECT reason, count(*) AS records
FROM clean.customer_rejects
GROUP BY reason
ORDER BY records DESC;

-- Create the table clean from a query
CREATE TABLE clean.customers AS
SELECT customer_key,
       (array_agg(crm_id ORDER BY signup_date, crm_id))[1]                                                 AS first_crm_id,
       (array_agg(full_name ORDER BY signup_date DESC, crm_id DESC))[1]                                    AS full_name,
       (array_agg(email ORDER BY (email IS NULL), signup_date DESC, crm_id DESC))[1]                       AS email,
       (array_agg(birthday ORDER BY (birthday IS NULL), signup_date DESC))[1]                              AS birthday,
       (array_agg(city ORDER BY (city IS NULL), signup_date DESC, crm_id DESC))[1]                         AS city,
       (array_agg(country ORDER BY (country IS NULL), signup_date DESC, crm_id DESC))[1]                   AS country,
       min(signup_date)                                                                                    AS first_signup_date,
       (array_agg(marketing_opt_in ORDER BY (marketing_opt_in IS NULL), signup_date DESC, crm_id DESC))[1] AS marketing_opt_in,
       count(*)                                                                                            AS source_records
FROM clean.customer_rows
GROUP BY customer_key;

-- Join clean
SELECT r.crm_id, r.signup_date, r.city AS record_city,
       c.city AS customer_city, c.first_signup_date
FROM clean.customer_rows AS r
JOIN clean.customers AS c USING (customer_key)
WHERE c.email = 'poppy.williams@yahoo.com'
ORDER BY r.crm_id;

-- Create the table clean from a query
CREATE TABLE clean.customer_emails AS
SELECT DISTINCT email, customer_key
FROM clean.customer_rows
WHERE email IS NOT NULL;

-- A subquery on clean
SELECT count(*) FILTER (WHERE lower(trim(customer_ref)) IN
         (SELECT email FROM clean.customers)) AS survivor_email_only,
       count(*) FILTER (WHERE lower(trim(customer_ref)) IN
         (SELECT email FROM clean.customer_emails)) AS all_emails
FROM ticketing.orders;

-- Query clean
SELECT count(*) FILTER (WHERE full_name LIKE '%,%' OR full_name ~ '^[A-Z]\. ') AS odd_names,
       count(*) FILTER (WHERE email IS NULL) AS no_email,
       count(*) FILTER (WHERE city IS NULL) AS no_city
FROM clean.customers;
