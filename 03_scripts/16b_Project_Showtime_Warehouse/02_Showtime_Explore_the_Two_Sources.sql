-- SQL for Everyone: From Zero to Confident
-- Project: Showtime Warehouse
-- Lesson: Showtime: Explore the Two Sources
-- Database: showtime (setup: 00_setup/showtime-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/showtime-explore-the-two-sources/

-- UNION ALL of two queries
SELECT 'crm' AS source, 'customers' AS tbl, count(*) AS row_count
FROM crm.customers
UNION ALL
SELECT 'ticketing', 'venues', count(*) FROM ticketing.venues
UNION ALL
SELECT 'ticketing', 'events', count(*) FROM ticketing.events
UNION ALL
SELECT 'ticketing', 'orders', count(*) FROM ticketing.orders
UNION ALL
SELECT 'ticketing', 'tickets', count(*) FROM ticketing.tickets;

-- Query crm
SELECT count(*) AS records,
       count(DISTINCT crm_id) AS distinct_ids,
       count(*) FILTER (WHERE nullif(trim(email), '') IS NULL) AS no_email,
       count(DISTINCT email) FILTER (WHERE nullif(trim(email), '') IS NOT NULL) AS raw_emails,
       count(DISTINCT lower(trim(email))) FILTER (WHERE nullif(trim(email), '') IS NOT NULL) AS clean_emails
FROM crm.customers;

-- Query crm
SELECT count(DISTINCT city) AS cities,
       count(DISTINCT country) AS countries,
       count(DISTINCT marketing_opt_in) AS opt_in_values
FROM crm.customers;

-- Group crm
SELECT lower(trim(email)) AS email,
       count(*) AS records,
       min(crm_id) AS first_id,
       max(crm_id) AS last_id
FROM crm.customers
WHERE nullif(trim(email), '') IS NOT NULL
GROUP BY lower(trim(email))
HAVING count(*) > 1
ORDER BY records DESC, email
LIMIT 3;

-- UNION ALL of two queries, A query with NOT EXISTS
SELECT 'ticket lines without an order' AS problem, count(*) AS n
FROM ticketing.tickets t
WHERE NOT EXISTS (SELECT 1 FROM ticketing.orders o WHERE o.order_id = t.order_id)
UNION ALL
SELECT 'orders without ticket lines', count(*)
FROM ticketing.orders o
WHERE NOT EXISTS (SELECT 1 FROM ticketing.tickets t WHERE t.order_id = o.order_id)
UNION ALL
SELECT 'ticket lines of deleted events', count(*)
FROM ticketing.tickets t
WHERE NOT EXISTS (SELECT 1 FROM ticketing.events e WHERE e.event_id = t.event_id)
ORDER BY n DESC;

-- A query with NOT EXISTS
SELECT event_id, count(*) AS lines
FROM ticketing.tickets t
WHERE NOT EXISTS (SELECT 1 FROM ticketing.events e WHERE e.event_id = t.event_id)
GROUP BY event_id
ORDER BY event_id;

-- Group ticketing
SELECT CASE WHEN price ~ '^[0-9]+\.[0-9]{2}$' THEN '62.00'
            WHEN price ~ '^[0-9]+,[0-9]{2} EUR$' THEN '62,00 EUR'
            WHEN price ~ '^EUR [0-9.]+$' THEN 'EUR 62.00'
            WHEN price ~ '^€[0-9.]+$' THEN '€62.00'
            WHEN price ~ '^[0-9]+$' THEN '62'
            ELSE 'other' END AS shape,
       count(*) AS lines
FROM ticketing.tickets
GROUP BY 1
ORDER BY lines DESC;

-- Query ticketing
SELECT count(*) AS orders,
       count(customer_ref) AS with_ref,
       count(*) FILTER (WHERE customer_ref <> lower(trim(customer_ref))) AS typed_differently
FROM ticketing.orders;

-- A query with EXISTS
SELECT count(*) AS orders,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM crm.customers c
                        WHERE c.email = o.customer_ref)) AS exact_match,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM crm.customers c
                        WHERE lower(trim(c.email)) = lower(trim(o.customer_ref)))) AS after_lower_trim
FROM ticketing.orders o;

-- A query with NOT EXISTS
SELECT CASE WHEN customer_ref IS NULL THEN 'no e-mail on the order'
            ELSE 'e-mail not in the CRM' END AS reason,
       count(*) AS orders
FROM ticketing.orders o
WHERE NOT EXISTS (SELECT 1 FROM crm.customers c
                  WHERE lower(trim(c.email)) = lower(trim(o.customer_ref)))
GROUP BY 1
ORDER BY orders DESC;
