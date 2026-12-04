-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: The Report Views
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-the-report-views/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'report_reader') THEN
    DROP OWNED BY report_reader;
    DROP ROLE report_reader;
  END IF;
END $$;
DROP MATERIALIZED VIEW IF EXISTS report_summary, mv_cohort_retention;
DROP VIEW IF EXISTS v_report_checks, v_funnel, v_segment_summary, v_cohort_retention, v_monthly_revenue;

SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);

CREATE VIEW monthly_revenue AS
SELECT date_trunc('month', o.order_date)::date AS month,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY 1;

CREATE VIEW cohort_activity AS
WITH monthly AS (
  SELECT o.buyer_id,
         date_trunc('month', o.order_date)::date AS active_month,
         count(DISTINCT o.order_id) AS orders,
         coalesce(sum(i.line_total), 0) AS revenue
  FROM clean_orders AS o
  LEFT JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY o.buyer_id, date_trunc('month', o.order_date)),
first_month AS (
  SELECT buyer_id, min(active_month) AS cohort
  FROM monthly
  GROUP BY buyer_id)
SELECT m.buyer_id,
       f.cohort,
       m.active_month,
       (extract(year FROM age(m.active_month, f.cohort)) * 12
        + extract(month FROM age(m.active_month, f.cohort)))::int AS month_index,
       m.orders,
       m.revenue
FROM monthly AS m
JOIN first_month AS f USING (buyer_id);

DROP VIEW IF EXISTS v_rfm_segments, v_rfm_base CASCADE;
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;
CREATE VIEW v_rfm_segments AS
WITH scored AS (
  SELECT buyer_id, recency_days, frequency, monetary,
         ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score,
         CASE WHEN frequency = 1 THEN 1
              WHEN frequency = 2 THEN 2
              WHEN frequency <= 4 THEN 3
              WHEN frequency <= 9 THEN 4
              ELSE 5 END AS f_score,
         ntile(5) OVER (ORDER BY monetary, buyer_id) AS m_score
  FROM v_rfm_base)
SELECT *,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
            WHEN r_score >= 3 THEN 'Potential'
            WHEN f_score >= 4 THEN 'At risk'
            WHEN f_score >= 2 THEN 'Needs attention'
            ELSE 'Lost' END AS segment
FROM scored;

DROP VIEW IF EXISTS v_seller_scorecard;
CREATE VIEW v_seller_scorecard AS
WITH delivered AS (
  SELECT p.seller_id,
         count(DISTINCT o.order_id) AS orders,
         sum(i.quantity) AS units,
         sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
outcome AS (
  SELECT p.seller_id,
         round(100.0 * count(DISTINCT o.order_id) FILTER (WHERE o.status = 'returned')
               / count(DISTINCT o.order_id), 1) AS returned_pct
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  GROUP BY p.seller_id),
catalog AS (
  SELECT seller_id, count(*) AS products
  FROM clean_products
  GROUP BY seller_id)
SELECT s.seller_id, s.seller_name, s.country, s.joined_date, s.status,
       c.products, d.orders, d.units,
       round(d.revenue) AS revenue,
       rank() OVER (ORDER BY d.revenue DESC) AS revenue_rank,
       round(100.0 * d.revenue / sum(d.revenue) OVER (), 1) AS share_pct,
       round(100.0 * sum(d.revenue) OVER (ORDER BY d.revenue DESC)
             / sum(d.revenue) OVER (), 1) AS cumulative_pct,
       round(d.revenue * s.commission_rate) AS commission,
       r.returned_pct
FROM sellers AS s
JOIN catalog AS c USING (seller_id)
LEFT JOIN delivered AS d USING (seller_id)
LEFT JOIN outcome AS r USING (seller_id);

DROP VIEW IF EXISTS v_review_quality;
CREATE VIEW v_review_quality AS
SELECT r.review_id, r.product_id, p.seller_id, p.category_name,
       r.buyer_id, r.rating,
       r.review_text IS NOT NULL AS has_text,
       r.created_at::date AS review_date,
       split_part(lower(b.email), '@', 2) AS email_domain,
       EXISTS (SELECT 1
         FROM orders AS o
         JOIN order_items AS oi USING (order_id)
         WHERE o.buyer_id = r.buyer_id
           AND oi.product_id = r.product_id
           AND o.status <> 'cancelled') AS verified
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
JOIN buyers AS b USING (buyer_id);

-- Create the view v_monthly_revenue
CREATE VIEW v_monthly_revenue AS
SELECT month, orders, revenue, avg_order,
       round(100.0 * (revenue - lag(revenue) OVER w) / lag(revenue) OVER w, 1) AS mom_pct,
       round(100.0 * (revenue - lag(revenue, 12) OVER w) / lag(revenue, 12) OVER w, 1) AS yoy_pct
FROM monthly_revenue
WINDOW w AS (ORDER BY month);

-- Query v_monthly_revenue
SELECT to_char(month, 'YYYY-MM') AS month, orders, revenue, mom_pct, yoy_pct
FROM v_monthly_revenue
WHERE month BETWEEN DATE '2025-09-01' AND DATE '2026-01-01'
ORDER BY month;

-- Create the view v_cohort_retention
CREATE VIEW v_cohort_retention AS
WITH sizes AS (
  SELECT cohort, count(*) AS cohort_size
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort)
SELECT a.cohort, a.month_index, s.cohort_size,
       count(*) AS active_buyers,
       round(100.0 * count(*) / s.cohort_size, 1) AS retention_pct
FROM cohort_activity AS a
JOIN sizes AS s USING (cohort)
GROUP BY a.cohort, a.month_index, s.cohort_size;

-- Query v_cohort_retention
SELECT to_char(cohort, 'YYYY-MM') AS cohort, month_index, cohort_size, active_buyers, retention_pct
FROM v_cohort_retention
WHERE cohort = DATE '2024-11-01'
  AND month_index <= 3
ORDER BY month_index;

-- Create the view v_segment_summary
CREATE VIEW v_segment_summary AS
SELECT segment,
       count(*) AS buyers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS buyers_pct,
       round(sum(monetary)) AS revenue,
       round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS revenue_pct
FROM v_rfm_segments
GROUP BY segment;

-- Query v_segment_summary
SELECT segment, buyers, buyers_pct, revenue, revenue_pct
FROM v_segment_summary
ORDER BY revenue DESC;

-- Create the view v_funnel
CREATE VIEW v_funnel AS
WITH s AS (
  SELECT session_id, device,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id, device),
d AS (
  SELECT device,
         count(*) AS visit,
         count(*) FILTER (WHERE viewed) AS product_view,
         count(*) FILTER (WHERE carted) AS add_to_cart,
         count(*) FILTER (WHERE checkout) AS checkout_start,
         count(*) FILTER (WHERE bought) AS purchase
  FROM s
  GROUP BY device)
SELECT d.device, x.step_no, x.step, x.sessions,
       round(100.0 * x.sessions / lag(x.sessions) OVER (PARTITION BY d.device ORDER BY x.step_no), 1) AS step_pct,
       round(100.0 * x.sessions / d.visit, 2) AS of_visits_pct
FROM d
CROSS JOIN LATERAL (VALUES (1, 'visit', d.visit), (2, 'product_view', d.product_view),
                           (3, 'add_to_cart', d.add_to_cart), (4, 'checkout_start', d.checkout_start),
                           (5, 'purchase', d.purchase)) AS x(step_no, step, sessions);

-- Query v_funnel
SELECT step, sessions, step_pct, of_visits_pct
FROM v_funnel
WHERE device = 'mobile'
ORDER BY step_no;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'report_reader') THEN
    DROP OWNED BY report_reader;
    DROP ROLE report_reader;
  END IF;
END $$;
DROP MATERIALIZED VIEW IF EXISTS report_summary, mv_cohort_retention;
DROP VIEW IF EXISTS v_report_checks, v_funnel, v_segment_summary, v_cohort_retention, v_monthly_revenue;

SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);

CREATE VIEW monthly_revenue AS
SELECT date_trunc('month', o.order_date)::date AS month,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY 1;

CREATE VIEW cohort_activity AS
WITH monthly AS (
  SELECT o.buyer_id,
         date_trunc('month', o.order_date)::date AS active_month,
         count(DISTINCT o.order_id) AS orders,
         coalesce(sum(i.line_total), 0) AS revenue
  FROM clean_orders AS o
  LEFT JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY o.buyer_id, date_trunc('month', o.order_date)),
first_month AS (
  SELECT buyer_id, min(active_month) AS cohort
  FROM monthly
  GROUP BY buyer_id)
SELECT m.buyer_id,
       f.cohort,
       m.active_month,
       (extract(year FROM age(m.active_month, f.cohort)) * 12
        + extract(month FROM age(m.active_month, f.cohort)))::int AS month_index,
       m.orders,
       m.revenue
FROM monthly AS m
JOIN first_month AS f USING (buyer_id);

DROP VIEW IF EXISTS v_rfm_segments, v_rfm_base CASCADE;
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;
CREATE VIEW v_rfm_segments AS
WITH scored AS (
  SELECT buyer_id, recency_days, frequency, monetary,
         ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score,
         CASE WHEN frequency = 1 THEN 1
              WHEN frequency = 2 THEN 2
              WHEN frequency <= 4 THEN 3
              WHEN frequency <= 9 THEN 4
              ELSE 5 END AS f_score,
         ntile(5) OVER (ORDER BY monetary, buyer_id) AS m_score
  FROM v_rfm_base)
SELECT *,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
            WHEN r_score >= 3 THEN 'Potential'
            WHEN f_score >= 4 THEN 'At risk'
            WHEN f_score >= 2 THEN 'Needs attention'
            ELSE 'Lost' END AS segment
FROM scored;

DROP VIEW IF EXISTS v_seller_scorecard;
CREATE VIEW v_seller_scorecard AS
WITH delivered AS (
  SELECT p.seller_id,
         count(DISTINCT o.order_id) AS orders,
         sum(i.quantity) AS units,
         sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
outcome AS (
  SELECT p.seller_id,
         round(100.0 * count(DISTINCT o.order_id) FILTER (WHERE o.status = 'returned')
               / count(DISTINCT o.order_id), 1) AS returned_pct
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  GROUP BY p.seller_id),
catalog AS (
  SELECT seller_id, count(*) AS products
  FROM clean_products
  GROUP BY seller_id)
SELECT s.seller_id, s.seller_name, s.country, s.joined_date, s.status,
       c.products, d.orders, d.units,
       round(d.revenue) AS revenue,
       rank() OVER (ORDER BY d.revenue DESC) AS revenue_rank,
       round(100.0 * d.revenue / sum(d.revenue) OVER (), 1) AS share_pct,
       round(100.0 * sum(d.revenue) OVER (ORDER BY d.revenue DESC)
             / sum(d.revenue) OVER (), 1) AS cumulative_pct,
       round(d.revenue * s.commission_rate) AS commission,
       r.returned_pct
FROM sellers AS s
JOIN catalog AS c USING (seller_id)
LEFT JOIN delivered AS d USING (seller_id)
LEFT JOIN outcome AS r USING (seller_id);

DROP VIEW IF EXISTS v_review_quality;
CREATE VIEW v_review_quality AS
SELECT r.review_id, r.product_id, p.seller_id, p.category_name,
       r.buyer_id, r.rating,
       r.review_text IS NOT NULL AS has_text,
       r.created_at::date AS review_date,
       split_part(lower(b.email), '@', 2) AS email_domain,
       EXISTS (SELECT 1
         FROM orders AS o
         JOIN order_items AS oi USING (order_id)
         WHERE o.buyer_id = r.buyer_id
           AND oi.product_id = r.product_id
           AND o.status <> 'cancelled') AS verified
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
JOIN buyers AS b USING (buyer_id);

CREATE VIEW v_monthly_revenue AS
SELECT month, orders, revenue, avg_order,
       round(100.0 * (revenue - lag(revenue) OVER w) / lag(revenue) OVER w, 1) AS mom_pct,
       round(100.0 * (revenue - lag(revenue, 12) OVER w) / lag(revenue, 12) OVER w, 1) AS yoy_pct
FROM monthly_revenue
WINDOW w AS (ORDER BY month);

CREATE VIEW v_cohort_retention AS
WITH sizes AS (
  SELECT cohort, count(*) AS cohort_size
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort)
SELECT a.cohort, a.month_index, s.cohort_size,
       count(*) AS active_buyers,
       round(100.0 * count(*) / s.cohort_size, 1) AS retention_pct
FROM cohort_activity AS a
JOIN sizes AS s USING (cohort)
GROUP BY a.cohort, a.month_index, s.cohort_size;

CREATE VIEW v_segment_summary AS
SELECT segment,
       count(*) AS buyers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS buyers_pct,
       round(sum(monetary)) AS revenue,
       round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS revenue_pct
FROM v_rfm_segments
GROUP BY segment;

CREATE VIEW v_funnel AS
WITH s AS (
  SELECT session_id, device,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id, device),
d AS (
  SELECT device,
         count(*) AS visit,
         count(*) FILTER (WHERE viewed) AS product_view,
         count(*) FILTER (WHERE carted) AS add_to_cart,
         count(*) FILTER (WHERE checkout) AS checkout_start,
         count(*) FILTER (WHERE bought) AS purchase
  FROM s
  GROUP BY device)
SELECT d.device, x.step_no, x.step, x.sessions,
       round(100.0 * x.sessions / lag(x.sessions) OVER (PARTITION BY d.device ORDER BY x.step_no), 1) AS step_pct,
       round(100.0 * x.sessions / d.visit, 2) AS of_visits_pct
FROM d
CROSS JOIN LATERAL (VALUES (1, 'visit', d.visit), (2, 'product_view', d.product_view),
                           (3, 'add_to_cart', d.add_to_cart), (4, 'checkout_start', d.checkout_start),
                           (5, 'purchase', d.purchase)) AS x(step_no, step, sessions);

-- Create the materialized view report_summary
CREATE MATERIALIZED VIEW report_summary AS
SELECT 1 AS sort_no, 'delivered revenue' AS kpi, sum(revenue) AS value, 'v_monthly_revenue' AS source
FROM v_monthly_revenue
UNION ALL
SELECT 2, 'delivered orders', sum(orders), 'v_monthly_revenue'
FROM v_monthly_revenue
UNION ALL
SELECT 3, 'average order value', round(sum(revenue) / sum(orders), 2), 'v_monthly_revenue'
FROM v_monthly_revenue
UNION ALL
SELECT 4, 'buyers with an order', sum(buyers), 'v_segment_summary'
FROM v_segment_summary
UNION ALL
SELECT 5, 'month-1 retention %', round(100.0 * sum(active_buyers) FILTER (WHERE month_index = 1)
                                   / sum(cohort_size) FILTER (WHERE month_index = 0), 1), 'v_cohort_retention'
FROM v_cohort_retention
WHERE cohort <= DATE '2025-06-01'
UNION ALL
SELECT 6, 'tracked sessions', sum(sessions), 'v_funnel'
FROM v_funnel
WHERE step = 'visit'
UNION ALL
SELECT 7, 'purchase sessions', sum(sessions), 'v_funnel'
FROM v_funnel
WHERE step = 'purchase'
UNION ALL
SELECT 8, 'Champions % of revenue', revenue_pct, 'v_segment_summary'
FROM v_segment_summary
WHERE segment = 'Champions'
UNION ALL
SELECT 9, 'top 10 sellers % of revenue', round(100.0 * sum(revenue) FILTER (WHERE revenue_rank <= 10) / sum(revenue), 1), 'v_seller_scorecard'
FROM v_seller_scorecard
UNION ALL
SELECT 10, 'unverified reviews', count(*), 'v_review_quality'
FROM v_review_quality
WHERE NOT verified;

CREATE UNIQUE INDEX report_summary_sort ON report_summary (sort_no);

-- Query report_summary
SELECT kpi, value, source
FROM report_summary
ORDER BY sort_no;

-- Create the view v_report_checks
CREATE VIEW v_report_checks AS
WITH c AS (
  SELECT 'orders: months vs source' AS check_name,
         (SELECT sum(orders) FROM v_monthly_revenue) AS report_value,
         (SELECT count(*) FROM orders WHERE status = 'delivered') AS source_value,
         0 AS tolerance
  UNION ALL
  SELECT 'revenue: months vs clean layer',
         (SELECT sum(revenue) FROM v_monthly_revenue),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         1
  UNION ALL
  SELECT 'revenue: sellers vs clean layer',
         (SELECT sum(revenue) FROM v_seller_scorecard),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         150
  UNION ALL
  SELECT 'buyers: segments vs source',
         (SELECT sum(buyers) FROM v_segment_summary),
         (SELECT count(DISTINCT buyer_id) FROM clean_orders WHERE status = 'delivered'),
         0
  UNION ALL
  SELECT 'purchases: funnel vs events',
         (SELECT sum(sessions) FROM v_funnel WHERE step = 'purchase'),
         (SELECT count(*) FROM site_events WHERE event_type = 'purchase'),
         0
  UNION ALL
  SELECT 'reviews: quality view vs table',
         (SELECT count(*) FROM v_review_quality),
         (SELECT count(*) FROM reviews),
         0)
SELECT check_name, report_value, source_value,
       round(report_value - source_value, 2) AS diff,
       abs(report_value - source_value) <= tolerance AS ok
FROM c;

-- Query v_report_checks
SELECT check_name, report_value, source_value, diff, ok
FROM v_report_checks;

-- Join clean_orders and order_items and clean_order_items, A query with NOT EXISTS
SELECT count(DISTINCT o.order_id) AS orders,
       count(DISTINCT o.order_id) FILTER (WHERE i.unit_price = 0) AS price_zero,
       count(DISTINCT o.order_id) FILTER (WHERE i.quantity < 0) AS negative_qty,
       count(DISTINCT o.buyer_id) AS buyers
FROM clean_orders AS o
JOIN order_items AS i USING (order_id)
WHERE o.status = 'delivered'
  AND NOT EXISTS (SELECT 1 FROM clean_order_items AS c WHERE c.order_id = o.order_id);

-- Create the view v_report_checks (or replace it)
CREATE OR REPLACE VIEW v_report_checks AS
WITH c AS (
  SELECT 'orders: months vs source' AS check_name,
         (SELECT sum(orders) FROM v_monthly_revenue) AS report_value,
         (SELECT count(*) FROM clean_orders AS o WHERE o.status = 'delivered' AND EXISTS (SELECT 1 FROM clean_order_items AS i WHERE i.order_id = o.order_id)) AS source_value,
         0 AS tolerance
  UNION ALL
  SELECT 'revenue: months vs clean layer',
         (SELECT sum(revenue) FROM v_monthly_revenue),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         1
  UNION ALL
  SELECT 'revenue: sellers vs clean layer',
         (SELECT sum(revenue) FROM v_seller_scorecard),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         150
  UNION ALL
  SELECT 'buyers: segments vs source',
         (SELECT sum(buyers) FROM v_segment_summary),
         (SELECT count(DISTINCT o.buyer_id) FROM clean_orders AS o WHERE o.status = 'delivered' AND EXISTS (SELECT 1 FROM clean_order_items AS i WHERE i.order_id = o.order_id)),
         0
  UNION ALL
  SELECT 'purchases: funnel vs events',
         (SELECT sum(sessions) FROM v_funnel WHERE step = 'purchase'),
         (SELECT count(*) FROM site_events WHERE event_type = 'purchase'),
         0
  UNION ALL
  SELECT 'reviews: quality view vs table',
         (SELECT count(*) FROM v_review_quality),
         (SELECT count(*) FROM reviews),
         0)
SELECT check_name, report_value, source_value,
       round(report_value - source_value, 2) AS diff,
       abs(report_value - source_value) <= tolerance AS ok
FROM c;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
SET client_min_messages = warning;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'report_reader') THEN
    DROP OWNED BY report_reader;
    DROP ROLE report_reader;
  END IF;
END $$;
DROP MATERIALIZED VIEW IF EXISTS report_summary, mv_cohort_retention;
DROP VIEW IF EXISTS v_report_checks, v_funnel, v_segment_summary, v_cohort_retention, v_monthly_revenue;

SET client_min_messages = warning;
DROP VIEW IF EXISTS clean_products, clean_order_items, clean_orders, buyers_clean, buyer_map, country_map CASCADE;
CREATE VIEW country_map AS
SELECT * FROM (VALUES
  ('us', 'US'), ('usa', 'US'), ('u.s.', 'US'), ('united states', 'US'),
  ('gb', 'GB'), ('uk', 'GB'), ('united kingdom', 'GB'),
  ('de', 'DE'), ('germany', 'DE'), ('fr', 'FR'), ('france', 'FR'),
  ('ca', 'CA'), ('canada', 'CA'), ('au', 'AU'), ('australia', 'AU'),
  ('es', 'ES'), ('spain', 'ES'), ('nl', 'NL'), ('netherlands', 'NL'),
  ('it', 'IT'), ('italy', 'IT'), ('se', 'SE'), ('sweden', 'SE'),
  ('br', 'BR'), ('brazil', 'BR'), ('jp', 'JP'), ('japan', 'JP'),
  ('in', 'IN'), ('india', 'IN')
) AS m(spelling, code);
CREATE VIEW buyer_map AS
SELECT buyer_id,
       min(buyer_id) OVER (PARTITION BY lower(email)) AS person_id
FROM buyers;
CREATE VIEW buyers_clean AS
SELECT b.buyer_id, b.first_name, b.last_name,
       lower(b.email) AS email,
       m.code AS country,
       min(b.signup_date) OVER (PARTITION BY p.person_id) AS signup_date,
       b.acquisition_channel
FROM buyers AS b
JOIN buyer_map AS p USING (buyer_id)
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(b.country))
WHERE b.buyer_id = p.person_id;
CREATE VIEW clean_orders AS
SELECT o.order_id,
       p.person_id AS buyer_id,
       o.order_date, o.status, o.payment_method,
       m.code AS shipping_country,
       o.shipping_fee, o.discount_code,
       o.order_date::date < c.signup_date AS before_signup
FROM orders AS o
JOIN buyer_map AS p USING (buyer_id)
JOIN buyers_clean AS c ON c.buyer_id = p.person_id
LEFT JOIN country_map AS m ON m.spelling = lower(btrim(o.shipping_country));
CREATE VIEW clean_order_items AS
SELECT order_item_id, order_id, product_id, quantity, unit_price,
       quantity * unit_price AS line_total,
       quantity >= 100 AS bulk_flag
FROM order_items
WHERE quantity > 0 AND unit_price > 0;
CREATE VIEW clean_products AS
SELECT p.product_id, p.seller_id, p.category_id,
       COALESCE(c.category_name, 'Uncategorised') AS category_name,
       COALESCE(c.department, 'Uncategorised') AS department,
       p.product_name,
       CASE WHEN p.price BETWEEN 1 AND 1000 THEN p.price END AS price,
       p.created_date, p.is_active
FROM products AS p
LEFT JOIN categories AS c USING (category_id);

CREATE VIEW monthly_revenue AS
SELECT date_trunc('month', o.order_date)::date AS month,
       count(DISTINCT o.order_id) AS orders,
       round(sum(i.line_total)) AS revenue,
       round(sum(i.line_total) / count(DISTINCT o.order_id), 2) AS avg_order
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY 1;

CREATE VIEW cohort_activity AS
WITH monthly AS (
  SELECT o.buyer_id,
         date_trunc('month', o.order_date)::date AS active_month,
         count(DISTINCT o.order_id) AS orders,
         coalesce(sum(i.line_total), 0) AS revenue
  FROM clean_orders AS o
  LEFT JOIN clean_order_items AS i USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY o.buyer_id, date_trunc('month', o.order_date)),
first_month AS (
  SELECT buyer_id, min(active_month) AS cohort
  FROM monthly
  GROUP BY buyer_id)
SELECT m.buyer_id,
       f.cohort,
       m.active_month,
       (extract(year FROM age(m.active_month, f.cohort)) * 12
        + extract(month FROM age(m.active_month, f.cohort)))::int AS month_index,
       m.orders,
       m.revenue
FROM monthly AS m
JOIN first_month AS f USING (buyer_id);

DROP VIEW IF EXISTS v_rfm_segments, v_rfm_base CASCADE;
CREATE VIEW v_rfm_base AS
SELECT o.buyer_id,
       DATE '2026-07-01' - max(o.order_date)::date AS recency_days,
       count(DISTINCT o.order_id) AS frequency,
       sum(i.line_total) AS monetary
FROM clean_orders AS o
JOIN clean_order_items AS i USING (order_id)
WHERE o.status = 'delivered'
GROUP BY o.buyer_id;
CREATE VIEW v_rfm_segments AS
WITH scored AS (
  SELECT buyer_id, recency_days, frequency, monetary,
         ntile(5) OVER (ORDER BY recency_days DESC, buyer_id) AS r_score,
         CASE WHEN frequency = 1 THEN 1
              WHEN frequency = 2 THEN 2
              WHEN frequency <= 4 THEN 3
              WHEN frequency <= 9 THEN 4
              ELSE 5 END AS f_score,
         ntile(5) OVER (ORDER BY monetary, buyer_id) AS m_score
  FROM v_rfm_base)
SELECT *,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
            WHEN r_score >= 3 THEN 'Potential'
            WHEN f_score >= 4 THEN 'At risk'
            WHEN f_score >= 2 THEN 'Needs attention'
            ELSE 'Lost' END AS segment
FROM scored;

DROP VIEW IF EXISTS v_seller_scorecard;
CREATE VIEW v_seller_scorecard AS
WITH delivered AS (
  SELECT p.seller_id,
         count(DISTINCT o.order_id) AS orders,
         sum(i.quantity) AS units,
         sum(i.line_total) AS revenue
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  WHERE o.status = 'delivered'
  GROUP BY p.seller_id),
outcome AS (
  SELECT p.seller_id,
         round(100.0 * count(DISTINCT o.order_id) FILTER (WHERE o.status = 'returned')
               / count(DISTINCT o.order_id), 1) AS returned_pct
  FROM clean_products AS p
  JOIN clean_order_items AS i USING (product_id)
  JOIN clean_orders AS o USING (order_id)
  GROUP BY p.seller_id),
catalog AS (
  SELECT seller_id, count(*) AS products
  FROM clean_products
  GROUP BY seller_id)
SELECT s.seller_id, s.seller_name, s.country, s.joined_date, s.status,
       c.products, d.orders, d.units,
       round(d.revenue) AS revenue,
       rank() OVER (ORDER BY d.revenue DESC) AS revenue_rank,
       round(100.0 * d.revenue / sum(d.revenue) OVER (), 1) AS share_pct,
       round(100.0 * sum(d.revenue) OVER (ORDER BY d.revenue DESC)
             / sum(d.revenue) OVER (), 1) AS cumulative_pct,
       round(d.revenue * s.commission_rate) AS commission,
       r.returned_pct
FROM sellers AS s
JOIN catalog AS c USING (seller_id)
LEFT JOIN delivered AS d USING (seller_id)
LEFT JOIN outcome AS r USING (seller_id);

DROP VIEW IF EXISTS v_review_quality;
CREATE VIEW v_review_quality AS
SELECT r.review_id, r.product_id, p.seller_id, p.category_name,
       r.buyer_id, r.rating,
       r.review_text IS NOT NULL AS has_text,
       r.created_at::date AS review_date,
       split_part(lower(b.email), '@', 2) AS email_domain,
       EXISTS (SELECT 1
         FROM orders AS o
         JOIN order_items AS oi USING (order_id)
         WHERE o.buyer_id = r.buyer_id
           AND oi.product_id = r.product_id
           AND o.status <> 'cancelled') AS verified
FROM reviews AS r
JOIN clean_products AS p USING (product_id)
JOIN buyers AS b USING (buyer_id);

CREATE VIEW v_monthly_revenue AS
SELECT month, orders, revenue, avg_order,
       round(100.0 * (revenue - lag(revenue) OVER w) / lag(revenue) OVER w, 1) AS mom_pct,
       round(100.0 * (revenue - lag(revenue, 12) OVER w) / lag(revenue, 12) OVER w, 1) AS yoy_pct
FROM monthly_revenue
WINDOW w AS (ORDER BY month);

CREATE VIEW v_cohort_retention AS
WITH sizes AS (
  SELECT cohort, count(*) AS cohort_size
  FROM cohort_activity
  WHERE month_index = 0
  GROUP BY cohort)
SELECT a.cohort, a.month_index, s.cohort_size,
       count(*) AS active_buyers,
       round(100.0 * count(*) / s.cohort_size, 1) AS retention_pct
FROM cohort_activity AS a
JOIN sizes AS s USING (cohort)
GROUP BY a.cohort, a.month_index, s.cohort_size;

CREATE VIEW v_segment_summary AS
SELECT segment,
       count(*) AS buyers,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS buyers_pct,
       round(sum(monetary)) AS revenue,
       round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS revenue_pct
FROM v_rfm_segments
GROUP BY segment;

CREATE VIEW v_funnel AS
WITH s AS (
  SELECT session_id, device,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id, device),
d AS (
  SELECT device,
         count(*) AS visit,
         count(*) FILTER (WHERE viewed) AS product_view,
         count(*) FILTER (WHERE carted) AS add_to_cart,
         count(*) FILTER (WHERE checkout) AS checkout_start,
         count(*) FILTER (WHERE bought) AS purchase
  FROM s
  GROUP BY device)
SELECT d.device, x.step_no, x.step, x.sessions,
       round(100.0 * x.sessions / lag(x.sessions) OVER (PARTITION BY d.device ORDER BY x.step_no), 1) AS step_pct,
       round(100.0 * x.sessions / d.visit, 2) AS of_visits_pct
FROM d
CROSS JOIN LATERAL (VALUES (1, 'visit', d.visit), (2, 'product_view', d.product_view),
                           (3, 'add_to_cart', d.add_to_cart), (4, 'checkout_start', d.checkout_start),
                           (5, 'purchase', d.purchase)) AS x(step_no, step, sessions);

CREATE MATERIALIZED VIEW report_summary AS
SELECT 1 AS sort_no, 'delivered revenue' AS kpi, sum(revenue) AS value, 'v_monthly_revenue' AS source
FROM v_monthly_revenue
UNION ALL
SELECT 2, 'delivered orders', sum(orders), 'v_monthly_revenue'
FROM v_monthly_revenue
UNION ALL
SELECT 3, 'average order value', round(sum(revenue) / sum(orders), 2), 'v_monthly_revenue'
FROM v_monthly_revenue
UNION ALL
SELECT 4, 'buyers with an order', sum(buyers), 'v_segment_summary'
FROM v_segment_summary
UNION ALL
SELECT 5, 'month-1 retention %', round(100.0 * sum(active_buyers) FILTER (WHERE month_index = 1)
                                   / sum(cohort_size) FILTER (WHERE month_index = 0), 1), 'v_cohort_retention'
FROM v_cohort_retention
WHERE cohort <= DATE '2025-06-01'
UNION ALL
SELECT 6, 'tracked sessions', sum(sessions), 'v_funnel'
FROM v_funnel
WHERE step = 'visit'
UNION ALL
SELECT 7, 'purchase sessions', sum(sessions), 'v_funnel'
FROM v_funnel
WHERE step = 'purchase'
UNION ALL
SELECT 8, 'Champions % of revenue', revenue_pct, 'v_segment_summary'
FROM v_segment_summary
WHERE segment = 'Champions'
UNION ALL
SELECT 9, 'top 10 sellers % of revenue', round(100.0 * sum(revenue) FILTER (WHERE revenue_rank <= 10) / sum(revenue), 1), 'v_seller_scorecard'
FROM v_seller_scorecard
UNION ALL
SELECT 10, 'unverified reviews', count(*), 'v_review_quality'
FROM v_review_quality
WHERE NOT verified;

CREATE UNIQUE INDEX report_summary_sort ON report_summary (sort_no);

CREATE OR REPLACE VIEW v_report_checks AS
WITH c AS (
  SELECT 'orders: months vs source' AS check_name,
         (SELECT sum(orders) FROM v_monthly_revenue) AS report_value,
         (SELECT count(*) FROM clean_orders AS o WHERE o.status = 'delivered' AND EXISTS (SELECT 1 FROM clean_order_items AS i WHERE i.order_id = o.order_id)) AS source_value,
         0 AS tolerance
  UNION ALL
  SELECT 'revenue: months vs clean layer',
         (SELECT sum(revenue) FROM v_monthly_revenue),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         1
  UNION ALL
  SELECT 'revenue: sellers vs clean layer',
         (SELECT sum(revenue) FROM v_seller_scorecard),
         (SELECT sum(i.line_total) FROM clean_orders AS o JOIN clean_order_items AS i USING (order_id) WHERE o.status = 'delivered'),
         150
  UNION ALL
  SELECT 'buyers: segments vs source',
         (SELECT sum(buyers) FROM v_segment_summary),
         (SELECT count(DISTINCT o.buyer_id) FROM clean_orders AS o WHERE o.status = 'delivered' AND EXISTS (SELECT 1 FROM clean_order_items AS i WHERE i.order_id = o.order_id)),
         0
  UNION ALL
  SELECT 'purchases: funnel vs events',
         (SELECT sum(sessions) FROM v_funnel WHERE step = 'purchase'),
         (SELECT count(*) FROM site_events WHERE event_type = 'purchase'),
         0
  UNION ALL
  SELECT 'reviews: quality view vs table',
         (SELECT count(*) FROM v_review_quality),
         (SELECT count(*) FROM reviews),
         0)
SELECT check_name, report_value, source_value,
       round(report_value - source_value, 2) AS diff,
       abs(report_value - source_value) <= tolerance AS ok
FROM c;

-- Create the materialized view mv_cohort_retention
CREATE MATERIALIZED VIEW mv_cohort_retention AS
SELECT cohort, month_index, cohort_size, active_buyers, retention_pct
FROM v_cohort_retention;

CREATE UNIQUE INDEX mv_cohort_retention_pk ON mv_cohort_retention (cohort, month_index);

-- Show the query plan
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF)
SELECT cohort, month_index, retention_pct
FROM mv_cohort_retention
WHERE cohort = DATE '2025-06-01'
  AND month_index = 1;

-- Refresh the materialized view CONCURRENTLY
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_cohort_retention;
REFRESH MATERIALIZED VIEW CONCURRENTLY report_summary;

-- A query without a table
COMMENT ON VIEW v_monthly_revenue IS 'One row per month: orders, revenue, growth rates';
COMMENT ON VIEW v_cohort_retention IS 'One row per first-order month and month index';
COMMENT ON VIEW v_segment_summary IS 'One row per RFM segment: buyers and revenue';
COMMENT ON VIEW v_funnel IS 'One row per device and funnel step, in sessions';
COMMENT ON VIEW v_report_checks IS 'Report totals against the clean layer: ok must be true';
COMMENT ON MATERIALIZED VIEW report_summary IS 'Ten headline numbers: refresh after every load';
COMMENT ON MATERIALIZED VIEW mv_cohort_retention IS 'Stored copy of v_cohort_retention';
COMMENT ON COLUMN v_seller_scorecard.orders IS 'Do not sum: one order can span several sellers';

SELECT c.relname AS object, obj_description(c.oid, 'pg_class') AS about
FROM pg_class AS c
WHERE c.relkind IN ('v', 'm')
  AND obj_description(c.oid, 'pg_class') IS NOT NULL
ORDER BY c.relname;

-- Create the role report_reader
CREATE ROLE report_reader NOLOGIN;
GRANT SELECT ON v_monthly_revenue, v_cohort_retention, v_rfm_segments, v_segment_summary, v_funnel,
                v_seller_scorecard, v_review_quality, v_report_checks, report_summary, mv_cohort_retention
TO report_reader;

-- A query without a table
SET ROLE report_reader;
SELECT kpi, value
FROM report_summary
ORDER BY sort_no
LIMIT 3;

-- A query without a table: fails on purpose
SET ROLE report_reader;
SELECT count(*) FROM orders;
