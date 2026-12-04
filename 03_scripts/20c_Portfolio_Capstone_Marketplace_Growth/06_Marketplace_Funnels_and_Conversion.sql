-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Marketplace Growth
-- Lesson: Marketplace: Funnels and Conversion
-- Database: marketplace (setup: 00_setup/marketplace-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/marketplace-funnels-and-conversion/

-- Group site_events
SELECT event_type,
       count(*) AS event_rows,
       count(DISTINCT session_id) AS sessions
FROM site_events
GROUP BY event_type
ORDER BY sessions DESC;

-- A CTE
WITH s AS (
  SELECT session_id,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id)
SELECT count(*) AS sessions,
       count(*) FILTER (WHERE viewed) AS viewed,
       count(*) FILTER (WHERE carted) AS carted,
       count(*) FILTER (WHERE checkout) AS checkout,
       count(*) FILTER (WHERE bought) AS bought,
       round(100.0 * count(*) FILTER (WHERE bought) / count(*), 2) AS conv_pct
FROM s;

-- Window function lag, first_value, A CTE
WITH steps AS (
  SELECT CASE event_type WHEN 'visit' THEN 1 WHEN 'product_view' THEN 2
                         WHEN 'add_to_cart' THEN 3 WHEN 'checkout_start' THEN 4
                         ELSE 5 END AS n,
         event_type AS step,
         count(DISTINCT session_id) AS sessions
  FROM site_events
  GROUP BY 1, 2)
SELECT n, step, sessions,
       round(100.0 * sessions / lag(sessions) OVER (ORDER BY n), 1) AS step_pct,
       round(100.0 * sessions / first_value(sessions) OVER (ORDER BY n), 2) AS of_visits_pct
FROM steps
ORDER BY n;

-- A CTE
WITH t AS (
  SELECT session_id,
         min(event_time) FILTER (WHERE event_type = 'product_view') AS t_view,
         min(event_time) FILTER (WHERE event_type = 'add_to_cart') AS t_cart,
         min(event_time) FILTER (WHERE event_type = 'checkout_start') AS t_checkout,
         min(event_time) FILTER (WHERE event_type = 'purchase') AS t_buy
  FROM site_events
  GROUP BY session_id)
SELECT count(*) FILTER (WHERE t_cart < t_view) AS cart_before_view,
       count(*) FILTER (WHERE t_checkout < t_cart) AS checkout_before_cart,
       count(*) FILTER (WHERE t_buy < t_checkout) AS buy_before_checkout,
       count(*) FILTER (WHERE t_cart IS NOT NULL AND t_view IS NULL) AS cart_without_view
FROM t;

-- A CTE
WITH s AS (
  SELECT session_id, device,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id, device)
SELECT device,
       count(*) AS sessions,
       round(100.0 * count(*) FILTER (WHERE viewed) / count(*), 1) AS view_pct,
       round(100.0 * count(*) FILTER (WHERE carted) / count(*) FILTER (WHERE viewed), 1) AS cart_pct,
       round(100.0 * count(*) FILTER (WHERE checkout) / count(*) FILTER (WHERE carted), 1) AS checkout_pct,
       round(100.0 * count(*) FILTER (WHERE bought) / count(*) FILTER (WHERE checkout), 1) AS buy_pct,
       round(100.0 * count(*) FILTER (WHERE bought) / count(*), 2) AS conv_pct
FROM s
GROUP BY device
ORDER BY sessions DESC;

-- A CTE
WITH s AS (
  SELECT session_id, device,
         min(event_time) AS started,
         bool_or(event_type = 'product_view') AS viewed,
         bool_or(event_type = 'add_to_cart') AS carted,
         bool_or(event_type = 'checkout_start') AS checkout,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id, device)
SELECT to_char(started, 'YYYY-MM') AS month,
       count(*) FILTER (WHERE checkout AND device = 'mobile') AS mobile_checkouts,
       round(100.0 * count(*) FILTER (WHERE bought AND device = 'mobile')
             / count(*) FILTER (WHERE checkout AND device = 'mobile'), 1) AS mobile_pct,
       round(100.0 * count(*) FILTER (WHERE bought AND device = 'desktop')
             / count(*) FILTER (WHERE checkout AND device = 'desktop'), 1) AS desktop_pct
FROM s
WHERE started >= '2025-07-01' AND started < '2026-01-01'
GROUP BY 1
ORDER BY 1;

-- A CTE
WITH s AS (
  SELECT session_id,
         bool_or(buyer_id IS NOT NULL) AS logged_in,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id)
SELECT CASE WHEN logged_in THEN 'logged in' ELSE 'guest' END AS visitor,
       count(*) AS sessions,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS share_pct,
       count(*) FILTER (WHERE bought) AS purchases,
       round(100.0 * count(*) FILTER (WHERE bought) / count(*), 2) AS conv_pct
FROM s
GROUP BY logged_in
ORDER BY sessions DESC;

-- Join site_events and s and buyers, A CTE
WITH s AS (
  SELECT session_id,
         max(buyer_id) AS buyer_id,
         bool_or(event_type = 'purchase') AS bought
  FROM site_events
  GROUP BY session_id)
SELECT coalesce(b.acquisition_channel, 'unknown') AS channel,
       count(*) AS sessions,
       count(*) FILTER (WHERE s.bought) AS purchases,
       round(100.0 * count(*) FILTER (WHERE s.bought) / count(*), 2) AS conv_pct
FROM s
JOIN buyers b USING (buyer_id)
GROUP BY 1
ORDER BY conv_pct DESC;
