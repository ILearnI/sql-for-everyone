-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: The Fact Table
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-the-fact-table/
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

-- ============================================================ CLEAN: orders and tickets
CREATE TABLE clean.orders AS
SELECT o.order_id, ce.customer_key,
       CASE WHEN o.order_ts ~ '^\d{4}' THEN to_timestamp(o.order_ts,'YYYY-MM-DD HH24:MI:SS')::timestamp ELSE to_timestamp(o.order_ts,'DD/MM/YYYY HH24:MI')::timestamp END AS order_ts,
       CASE lower(trim(o.channel)) WHEN 'box_office' THEN 'box office' WHEN 'mobile app' THEN 'app' ELSE lower(trim(o.channel)) END AS channel,
       coalesce(replace(lower(trim(o.payment_method)),'_',' '),'unknown') AS payment_method,
       CASE lower(trim(o.status)) WHEN 'canceled' THEN 'cancelled' ELSE lower(trim(o.status)) END AS status
FROM raw.orders o LEFT JOIN clean.customer_emails ce ON ce.email = lower(trim(o.customer_ref));
ALTER TABLE clean.orders ADD PRIMARY KEY (order_id);

CREATE TABLE clean.tickets_staged AS
SELECT t.ticket_id, t.order_id, t.event_id,
       CASE upper(trim(t.seat_category)) WHEN 'CAT A' THEN 'A' WHEN 'CAT B' THEN 'B' WHEN 'CAT C' THEN 'C' WHEN 'GA' THEN 'STANDING' ELSE upper(trim(t.seat_category)) END AS seat_category,
       CASE WHEN replace(regexp_replace(t.price,'[^0-9,.\-]','','g'),',','.') ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN replace(regexp_replace(t.price,'[^0-9,.\-]','','g'),',','.')::numeric END AS unit_price,
       t.quantity, upper(trim(t.discount_code)) AS discount_code
FROM raw.tickets t;
ALTER TABLE clean.tickets_staged ADD COLUMN reject_reason text;
UPDATE clean.tickets_staged s SET reject_reason = CASE
   WHEN NOT EXISTS (SELECT 1 FROM clean.orders o WHERE o.order_id = s.order_id) THEN 'no_order'
   WHEN NOT EXISTS (SELECT 1 FROM clean.events e WHERE e.event_id = s.event_id) THEN 'missing_event'
   WHEN s.unit_price IS NULL OR s.unit_price < 0 OR s.unit_price >= 1000 THEN 'bad_price'
   WHEN s.quantity IS NULL OR s.quantity < 1 OR s.quantity > 10 THEN 'bad_quantity' END;
CREATE TABLE clean.ticket_rejects AS SELECT * FROM clean.tickets_staged WHERE reject_reason IS NOT NULL;
CREATE TABLE clean.tickets AS
SELECT s.ticket_id, s.order_id, s.event_id, s.seat_category, s.unit_price, s.quantity, coalesce(d.pct,0) AS discount_pct,
       round(s.unit_price * s.quantity, 2) AS gross_amount,
       round(s.unit_price * s.quantity * (1 - coalesce(d.pct,0)/100), 2) AS net_amount
FROM clean.tickets_staged s LEFT JOIN clean.discount_codes d ON d.code = s.discount_code
WHERE s.reject_reason IS NULL;
ALTER TABLE clean.tickets ADD PRIMARY KEY (ticket_id);
DROP TABLE clean.tickets_staged;

-- ============================================================ DW: star schema
CREATE TABLE dw.dim_date AS
SELECT to_char(d,'YYYYMMDD')::int AS date_key, d::date AS full_date, extract(year FROM d)::int AS year, extract(quarter FROM d)::int AS quarter,
       extract(month FROM d)::int AS month, to_char(d,'FMMonth') AS month_name, extract(isodow FROM d)::int AS day_of_week,
       to_char(d,'FMDay') AS day_name, extract(isodow FROM d) >= 6 AS is_weekend
FROM generate_series(date '2023-10-01', date '2026-03-31', interval '1 day') d;
ALTER TABLE dw.dim_date ADD PRIMARY KEY (date_key);

CREATE TABLE dw.dim_customer AS
SELECT 0 AS customer_key, 'Unknown / guest' AS full_name, NULL::text AS email, NULL::date AS birthday, NULL::text AS city, NULL::text AS country,
       NULL::date AS first_signup_date, NULL::boolean AS marketing_opt_in
UNION ALL
SELECT customer_key, full_name, email, birthday, city, country, first_signup_date, marketing_opt_in FROM clean.customers;
ALTER TABLE dw.dim_customer ADD PRIMARY KEY (customer_key);

CREATE TABLE dw.dim_event AS
SELECT e.event_id AS event_key, e.title, e.category, e.status, e.event_ts, v.venue_id, v.name AS venue_name, v.city AS venue_city, v.country AS venue_country, v.capacity AS venue_capacity
FROM clean.events e JOIN clean.venues v USING (venue_id);
ALTER TABLE dw.dim_event ADD PRIMARY KEY (event_key);

-- Join clean
SELECT o.status, count(*) AS lines, sum(t.quantity) AS seats
FROM clean.tickets t
JOIN clean.orders o USING (order_id)
GROUP BY o.status
ORDER BY lines DESC;

-- Join clean
SELECT count(*) AS lines,
       count(*) FILTER (WHERE o.customer_key IS NULL) AS guest_lines
FROM clean.tickets t
JOIN clean.orders o USING (order_id)
WHERE o.status IN ('paid', 'refunded');

-- Join clean
SELECT t.ticket_id,
       coalesce(o.customer_key, 0) AS customer_key,
       t.event_id AS event_key,
       to_char(o.order_ts, 'YYYYMMDD')::int AS order_date_key,
       to_char(e.event_ts, 'YYYYMMDD')::int AS event_date_key,
       t.quantity, t.net_amount
FROM clean.tickets t
JOIN clean.orders o USING (order_id)
JOIN clean.events e ON e.event_id = t.event_id
WHERE o.status IN ('paid', 'refunded')
ORDER BY t.ticket_id
LIMIT 4;

-- Create the table dw from a query
CREATE TABLE dw.fact_ticket_sales AS
SELECT t.ticket_id AS ticket_line_id,
       coalesce(o.customer_key, 0) AS customer_key,
       t.event_id AS event_key,
       to_char(o.order_ts, 'YYYYMMDD')::int AS order_date_key,
       to_char(e.event_ts, 'YYYYMMDD')::int AS event_date_key,
       o.channel, o.payment_method, o.status AS order_status, t.seat_category,
       t.quantity, t.unit_price, t.discount_pct, t.gross_amount, t.net_amount,
       CASE WHEN o.status = 'paid' THEN t.net_amount ELSE 0 END AS revenue,
       CASE WHEN o.status = 'refunded' THEN t.net_amount ELSE 0 END AS refunded_amount
FROM clean.tickets t
JOIN clean.orders o USING (order_id)
JOIN clean.events e ON e.event_id = t.event_id
WHERE o.status IN ('paid', 'refunded');

-- Change the table dw
ALTER TABLE dw.fact_ticket_sales
  ADD PRIMARY KEY (ticket_line_id),
  ADD FOREIGN KEY (customer_key) REFERENCES dw.dim_customer,
  ADD FOREIGN KEY (event_key) REFERENCES dw.dim_event,
  ADD FOREIGN KEY (order_date_key) REFERENCES dw.dim_date,
  ADD FOREIGN KEY (event_date_key) REFERENCES dw.dim_date;

-- Query dw
SELECT count(*) AS fact_rows,
       count(DISTINCT ticket_line_id) AS distinct_lines,
       count(*) FILTER (WHERE order_status = 'paid') AS paid,
       count(*) FILTER (WHERE order_status = 'refunded') AS refunded
FROM dw.fact_ticket_sales;

-- LEFT JOIN of dw
SELECT (SELECT count(*) FROM dw.fact_ticket_sales f
        LEFT JOIN dw.dim_customer c USING (customer_key)
        WHERE c.customer_key IS NULL) AS no_customer,
       (SELECT count(*) FROM dw.fact_ticket_sales f
        LEFT JOIN dw.dim_event e USING (event_key)
        WHERE e.event_key IS NULL) AS no_event,
       (SELECT count(*) FROM dw.fact_ticket_sales f
        LEFT JOIN dw.dim_date d ON d.date_key = f.order_date_key
        WHERE d.date_key IS NULL) AS no_order_day,
       (SELECT count(*) FROM dw.fact_ticket_sales f
        LEFT JOIN dw.dim_date d ON d.date_key = f.event_date_key
        WHERE d.date_key IS NULL) AS no_event_day;

-- Insert rows into dw: fails on purpose
INSERT INTO dw.fact_ticket_sales
  (ticket_line_id, customer_key, event_key, order_date_key, event_date_key, quantity)
VALUES (999999, 999999, 1, 20240101, 20240102, 1);

-- A subquery on clean
SELECT (SELECT count(*) FROM clean.tickets) AS clean_lines,
       count(*) AS fact_rows,
       (SELECT count(*) FROM clean.tickets) - count(*) AS cancelled_lines
FROM dw.fact_ticket_sales;

-- Query dw
SELECT sum(quantity) AS seats, sum(revenue) AS revenue,
       sum(refunded_amount) AS refunded, sum(net_amount) AS net
FROM dw.fact_ticket_sales;

-- Join dw
SELECT e.category, count(*) AS lines, sum(f.quantity) AS seats,
       round(sum(f.revenue)) AS revenue
FROM dw.fact_ticket_sales f
JOIN dw.dim_event e USING (event_key)
GROUP BY e.category
ORDER BY revenue DESC;
