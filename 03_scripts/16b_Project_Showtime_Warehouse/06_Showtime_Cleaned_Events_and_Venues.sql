-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Cleaned Events and Venues
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-cleaned-events-and-venues/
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

-- ============================================================ CLEAN: lookup tables (the standardisation rules)
CREATE TABLE clean.city_map (variant text PRIMARY KEY, city text NOT NULL, country text NOT NULL);
INSERT INTO clean.city_map VALUES
 ('london','London','United Kingdom'),('londen','London','United Kingdom'),('manchester','Manchester','United Kingdom'),('manchestr','Manchester','United Kingdom'),
 ('dublin','Dublin','Ireland'),('baile atha cliath','Dublin','Ireland'),('berlin','Berlin','Germany'),('munich','Munich','Germany'),('münchen','Munich','Germany'),('muenchen','Munich','Germany'),
 ('paris','Paris','France'),('lyon','Lyon','France'),('madrid','Madrid','Spain'),('barcelona','Barcelona','Spain'),('barna','Barcelona','Spain'),
 ('amsterdam','Amsterdam','Netherlands'),('a''dam','Amsterdam','Netherlands'),('milan','Milan','Italy'),('milano','Milan','Italy');
CREATE TABLE clean.country_map (variant text PRIMARY KEY, country text NOT NULL);
INSERT INTO clean.country_map VALUES
 ('united kingdom','United Kingdom'),('uk','United Kingdom'),('u.k.','United Kingdom'),('gb','United Kingdom'),('great britain','United Kingdom'),
 ('ireland','Ireland'),('ie','Ireland'),('eire','Ireland'),('germany','Germany'),('de','Germany'),('deutschland','Germany'),('france','France'),('fr','France'),
 ('spain','Spain'),('es','Spain'),('españa','Spain'),('netherlands','Netherlands'),('the netherlands','Netherlands'),('nl','Netherlands'),('holland','Netherlands'),
 ('italy','Italy'),('it','Italy'),('italia','Italy');
CREATE TABLE clean.category_map (variant text PRIMARY KEY, category text NOT NULL);
INSERT INTO clean.category_map VALUES ('concert','concert'),('live music','concert'),('gig','concert'),('theatre','theatre'),('theater','theatre'),('play','theatre'),
 ('comedy','comedy'),('stand-up','comedy'),('stand up','comedy'),('sport','sport'),('sports','sport'),('festival','festival'),('fest','festival');
CREATE TABLE clean.discount_codes (code text PRIMARY KEY, pct numeric NOT NULL);
INSERT INTO clean.discount_codes VALUES ('EARLY10',10),('STUDENT15',15),('VIP20',20),('SUMMER5',5),('FRIENDS25',25);

-- date parsing helper (the three text formats seen in the sources); NULL when it does not match
CREATE FUNCTION clean.parse_date(t text) RETURNS date LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN t ~ '^\d{4}-\d{2}-\d{2}' THEN substr(t,1,10)::date
    WHEN t ~ '^\d{2}/\d{2}/\d{4}' THEN to_date(substr(t,1,10),'DD/MM/YYYY')
    WHEN t ~ '^[A-Za-z]{3} \d{1,2}, \d{4}$' THEN to_date(t,'Mon DD, YYYY')
    WHEN t ~ '^\d{2} [A-Za-z]{3} \d{4}$' THEN to_date(t,'DD Mon YYYY')
  END $$;

-- ============================================================ CLEAN: customers
CREATE TABLE clean.customer_rows AS
WITH c AS (
  SELECT crm_id,
         nullif(lower(trim(email)),'')                                         AS email,
         lower(regexp_replace(trim(full_name),'\s+',' ','g'))                  AS name_key,
         initcap(regexp_replace(trim(full_name),'\s+',' ','g'))                AS full_name,
         nullif(regexp_replace(phone,'[^0-9+]','','g'),'')                     AS phone,
         clean.parse_date(birthday)                                            AS birthday,
         clean.parse_date(signup_date)                                         AS signup_date,
         nullif(lower(trim(city)),'')    AS city_k, nullif(lower(trim(country)),'') AS country_k,
         CASE lower(trim(marketing_opt_in)) WHEN 'y' THEN true WHEN 'yes' THEN true WHEN 'n' THEN false WHEN 'no' THEN false END AS marketing_opt_in
  FROM raw.customers),
g1 AS (SELECT *, min(crm_id) OVER (PARTITION BY coalesce(email, crm_id)) AS g1 FROM c),
g2 AS (SELECT *, min(g1) OVER (PARTITION BY CASE WHEN birthday IS NOT NULL THEN name_key || '|' || birthday ELSE crm_id END) AS g2 FROM g1)
SELECT g2.crm_id, dense_rank() OVER (ORDER BY g2.g2) AS customer_key, g2.email, g2.full_name, g2.phone, g2.birthday, g2.signup_date,
       cm.city AS city,
       coalesce(cm.country, ko.country) AS country, g2.marketing_opt_in
FROM g2 LEFT JOIN clean.city_map cm ON cm.variant = g2.city_k LEFT JOIN clean.country_map ko ON ko.variant = g2.country_k;
-- one row per customer: the NEWEST CRM record supplies the current attributes (the customer's latest city), the first record the signup date
CREATE TABLE clean.customers AS
SELECT customer_key,
       (array_agg(crm_id ORDER BY signup_date, crm_id))[1]                                                   AS first_crm_id,
       (array_agg(full_name ORDER BY signup_date DESC, crm_id DESC))[1]                                      AS full_name,
       (array_agg(email ORDER BY (email IS NULL), signup_date DESC, crm_id DESC))[1]                         AS email,
       (array_agg(birthday ORDER BY (birthday IS NULL), signup_date DESC))[1]                                AS birthday,
       (array_agg(city ORDER BY (city IS NULL), signup_date DESC, crm_id DESC))[1]                           AS city,
       (array_agg(country ORDER BY (country IS NULL), signup_date DESC, crm_id DESC))[1]                     AS country,
       min(signup_date)                                                                                      AS first_signup_date,
       (array_agg(marketing_opt_in ORDER BY (marketing_opt_in IS NULL), signup_date DESC, crm_id DESC))[1]   AS marketing_opt_in,
       count(*)                                                                                              AS source_records
FROM clean.customer_rows GROUP BY customer_key;
ALTER TABLE clean.customers ADD PRIMARY KEY (customer_key);
CREATE TABLE clean.customer_emails AS   -- every e-mail ever seen in the CRM -> customer (used to match orders)
SELECT DISTINCT email, customer_key FROM clean.customer_rows WHERE email IS NOT NULL;
ALTER TABLE clean.customer_emails ADD PRIMARY KEY (email);
DROP TABLE clean.category_map;

-- Query raw
SELECT count(*) AS venues,
       count(DISTINCT city) AS spellings,
       count(DISTINCT lower(trim(city))) AS after_lower,
       count(*) FILTER (WHERE name <> trim(name)) AS padded_names
FROM raw.venues;

-- LEFT JOIN of raw and clean
SELECT DISTINCT lower(trim(v.city)) AS unmapped_city
FROM raw.venues v
LEFT JOIN clean.city_map cm ON cm.variant = lower(trim(v.city))
WHERE cm.variant IS NULL;

-- Create the table clean from a query
CREATE TABLE clean.venues AS
SELECT v.venue_id, trim(v.name) AS name, cm.city, cm.country, v.capacity
FROM raw.venues v
JOIN clean.city_map cm ON cm.variant = lower(trim(v.city));
ALTER TABLE clean.venues ADD PRIMARY KEY (venue_id);

-- Join raw and clean
SELECT r.venue_id, '[' || r.name || ']' AS raw_name, r.city AS raw_city,
       c.name, c.city, c.country
FROM raw.venues r
JOIN clean.venues c USING (venue_id)
WHERE r.name <> c.name OR r.city <> c.city
ORDER BY r.venue_id;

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

-- ============================================================ CLEAN: lookup tables (the standardisation rules)
CREATE TABLE clean.city_map (variant text PRIMARY KEY, city text NOT NULL, country text NOT NULL);
INSERT INTO clean.city_map VALUES
 ('london','London','United Kingdom'),('londen','London','United Kingdom'),('manchester','Manchester','United Kingdom'),('manchestr','Manchester','United Kingdom'),
 ('dublin','Dublin','Ireland'),('baile atha cliath','Dublin','Ireland'),('berlin','Berlin','Germany'),('munich','Munich','Germany'),('münchen','Munich','Germany'),('muenchen','Munich','Germany'),
 ('paris','Paris','France'),('lyon','Lyon','France'),('madrid','Madrid','Spain'),('barcelona','Barcelona','Spain'),('barna','Barcelona','Spain'),
 ('amsterdam','Amsterdam','Netherlands'),('a''dam','Amsterdam','Netherlands'),('milan','Milan','Italy'),('milano','Milan','Italy');
CREATE TABLE clean.country_map (variant text PRIMARY KEY, country text NOT NULL);
INSERT INTO clean.country_map VALUES
 ('united kingdom','United Kingdom'),('uk','United Kingdom'),('u.k.','United Kingdom'),('gb','United Kingdom'),('great britain','United Kingdom'),
 ('ireland','Ireland'),('ie','Ireland'),('eire','Ireland'),('germany','Germany'),('de','Germany'),('deutschland','Germany'),('france','France'),('fr','France'),
 ('spain','Spain'),('es','Spain'),('españa','Spain'),('netherlands','Netherlands'),('the netherlands','Netherlands'),('nl','Netherlands'),('holland','Netherlands'),
 ('italy','Italy'),('it','Italy'),('italia','Italy');
CREATE TABLE clean.category_map (variant text PRIMARY KEY, category text NOT NULL);
INSERT INTO clean.category_map VALUES ('concert','concert'),('live music','concert'),('gig','concert'),('theatre','theatre'),('theater','theatre'),('play','theatre'),
 ('comedy','comedy'),('stand-up','comedy'),('stand up','comedy'),('sport','sport'),('sports','sport'),('festival','festival'),('fest','festival');
CREATE TABLE clean.discount_codes (code text PRIMARY KEY, pct numeric NOT NULL);
INSERT INTO clean.discount_codes VALUES ('EARLY10',10),('STUDENT15',15),('VIP20',20),('SUMMER5',5),('FRIENDS25',25);

-- date parsing helper (the three text formats seen in the sources); NULL when it does not match
CREATE FUNCTION clean.parse_date(t text) RETURNS date LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN t ~ '^\d{4}-\d{2}-\d{2}' THEN substr(t,1,10)::date
    WHEN t ~ '^\d{2}/\d{2}/\d{4}' THEN to_date(substr(t,1,10),'DD/MM/YYYY')
    WHEN t ~ '^[A-Za-z]{3} \d{1,2}, \d{4}$' THEN to_date(t,'Mon DD, YYYY')
    WHEN t ~ '^\d{2} [A-Za-z]{3} \d{4}$' THEN to_date(t,'DD Mon YYYY')
  END $$;

-- ============================================================ CLEAN: customers
CREATE TABLE clean.customer_rows AS
WITH c AS (
  SELECT crm_id,
         nullif(lower(trim(email)),'')                                         AS email,
         lower(regexp_replace(trim(full_name),'\s+',' ','g'))                  AS name_key,
         initcap(regexp_replace(trim(full_name),'\s+',' ','g'))                AS full_name,
         nullif(regexp_replace(phone,'[^0-9+]','','g'),'')                     AS phone,
         clean.parse_date(birthday)                                            AS birthday,
         clean.parse_date(signup_date)                                         AS signup_date,
         nullif(lower(trim(city)),'')    AS city_k, nullif(lower(trim(country)),'') AS country_k,
         CASE lower(trim(marketing_opt_in)) WHEN 'y' THEN true WHEN 'yes' THEN true WHEN 'n' THEN false WHEN 'no' THEN false END AS marketing_opt_in
  FROM raw.customers),
g1 AS (SELECT *, min(crm_id) OVER (PARTITION BY coalesce(email, crm_id)) AS g1 FROM c),
g2 AS (SELECT *, min(g1) OVER (PARTITION BY CASE WHEN birthday IS NOT NULL THEN name_key || '|' || birthday ELSE crm_id END) AS g2 FROM g1)
SELECT g2.crm_id, dense_rank() OVER (ORDER BY g2.g2) AS customer_key, g2.email, g2.full_name, g2.phone, g2.birthday, g2.signup_date,
       cm.city AS city,
       coalesce(cm.country, ko.country) AS country, g2.marketing_opt_in
FROM g2 LEFT JOIN clean.city_map cm ON cm.variant = g2.city_k LEFT JOIN clean.country_map ko ON ko.variant = g2.country_k;
-- one row per customer: the NEWEST CRM record supplies the current attributes (the customer's latest city), the first record the signup date
CREATE TABLE clean.customers AS
SELECT customer_key,
       (array_agg(crm_id ORDER BY signup_date, crm_id))[1]                                                   AS first_crm_id,
       (array_agg(full_name ORDER BY signup_date DESC, crm_id DESC))[1]                                      AS full_name,
       (array_agg(email ORDER BY (email IS NULL), signup_date DESC, crm_id DESC))[1]                         AS email,
       (array_agg(birthday ORDER BY (birthday IS NULL), signup_date DESC))[1]                                AS birthday,
       (array_agg(city ORDER BY (city IS NULL), signup_date DESC, crm_id DESC))[1]                           AS city,
       (array_agg(country ORDER BY (country IS NULL), signup_date DESC, crm_id DESC))[1]                     AS country,
       min(signup_date)                                                                                      AS first_signup_date,
       (array_agg(marketing_opt_in ORDER BY (marketing_opt_in IS NULL), signup_date DESC, crm_id DESC))[1]   AS marketing_opt_in,
       count(*)                                                                                              AS source_records
FROM clean.customer_rows GROUP BY customer_key;
ALTER TABLE clean.customers ADD PRIMARY KEY (customer_key);
CREATE TABLE clean.customer_emails AS   -- every e-mail ever seen in the CRM -> customer (used to match orders)
SELECT DISTINCT email, customer_key FROM clean.customer_rows WHERE email IS NOT NULL;
ALTER TABLE clean.customer_emails ADD PRIMARY KEY (email);

-- ============================================================ CLEAN: venues and events
CREATE TABLE clean.venues AS
SELECT v.venue_id, trim(v.name) AS name, cm.city, cm.country, v.capacity
FROM raw.venues v JOIN clean.city_map cm ON cm.variant = lower(trim(v.city));
ALTER TABLE clean.venues ADD PRIMARY KEY (venue_id);
CREATE TABLE clean.events AS
SELECT e.event_id, trim(e.title) AS title, k.category, e.venue_id,
       CASE WHEN e.event_date ~ '^\d{4}' THEN to_timestamp(e.event_date,'YYYY-MM-DD HH24:MI')::timestamp ELSE to_timestamp(e.event_date,'DD/MM/YYYY HH24:MI')::timestamp END AS event_ts,
       lower(trim(e.status)) AS status
FROM raw.events e JOIN clean.category_map k ON k.variant = lower(trim(e.category));
ALTER TABLE clean.events ADD PRIMARY KEY (event_id);
DROP TABLE clean.events; DROP TABLE clean.category_map;

-- Query raw
SELECT count(DISTINCT category) AS raw_categories,
       count(DISTINCT lower(trim(category))) AS after_lower,
       count(DISTINCT status) AS raw_statuses,
       count(DISTINCT lower(trim(status))) AS statuses_after,
       count(*) FILTER (WHERE event_date ~ '^\d{4}-') AS iso_dates,
       count(*) FILTER (WHERE event_date ~ '^\d{2}/') AS slash_dates
FROM raw.events;

-- Create the table clean from a query
CREATE TABLE clean.category_map AS
SELECT * FROM (VALUES
  ('concert','concert'),('live music','concert'),('gig','concert'),
  ('theatre','theatre'),('theater','theatre'),('play','theatre'),
  ('comedy','comedy'),('stand-up','comedy'),('stand up','comedy'),
  ('sport','sport'),('sports','sport'),
  ('festival','festival'),('fest','festival')) AS t(variant, category);

-- Join raw and clean
SELECT (SELECT count(*) FROM raw.events) AS raw_events, count(*) AS matched
FROM raw.events e
JOIN clean.category_map k ON k.variant = lower(trim(e.category));

-- Create the table clean from a query
CREATE TABLE clean.events AS
SELECT e.event_id, trim(e.title) AS title, k.category, e.venue_id,
       CASE WHEN e.event_date ~ '^\d{4}-' THEN to_timestamp(e.event_date, 'YYYY-MM-DD HH24:MI')::timestamp
            ELSE to_timestamp(e.event_date, 'DD/MM/YYYY HH24:MI')::timestamp END AS event_ts,
       lower(trim(e.status)) AS status
FROM raw.events e
JOIN clean.category_map k ON k.variant = lower(trim(e.category));
ALTER TABLE clean.events ADD PRIMARY KEY (event_id);

-- Join raw and clean
SELECT r.event_id, r.category AS raw_category, r.event_date AS raw_date, r.status AS raw_status,
       c.category, c.event_ts, c.status
FROM raw.events r
JOIN clean.events c USING (event_id)
WHERE r.event_date ~ '^\d{2}/' AND r.category <> c.category AND r.status <> c.status
ORDER BY r.event_id;

-- Group clean
SELECT category, count(*) AS events,
       count(*) FILTER (WHERE status = 'completed') AS completed,
       count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
       count(*) FILTER (WHERE status = 'scheduled') AS scheduled
FROM clean.events
GROUP BY category
ORDER BY events DESC;

-- A query with NOT EXISTS
SELECT t.event_id, count(*) AS lines, sum(t.quantity) AS seats
FROM raw.tickets t
WHERE NOT EXISTS (SELECT 1 FROM clean.events e WHERE e.event_id = t.event_id)
GROUP BY t.event_id
ORDER BY t.event_id;
