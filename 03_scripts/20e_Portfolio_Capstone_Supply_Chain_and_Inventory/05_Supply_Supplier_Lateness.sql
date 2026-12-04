-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Supplier Lateness
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-supplier-lateness/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Join po_lines and purchase_orders
SELECT l.line_no, p.promised_date, l.received_date,
       l.received_date - p.promised_date AS days_late
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
WHERE po_id = 1003
ORDER BY l.line_no;

-- Join po_lines and purchase_orders
SELECT count(*) AS all_lines,
       count(l.received_date) AS received,
       count(*) FILTER (WHERE l.received_date > p.promised_date) AS late,
       round(100.0 * count(*) FILTER (WHERE l.received_date > p.promised_date) / count(*), 1) AS pct_of_all,
       round(100.0 * count(*) FILTER (WHERE l.received_date > p.promised_date) / count(l.received_date), 1) AS pct_of_received
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id);

-- Join po_lines and purchase_orders and suppliers
SELECT s.supplier_id, s.name, s.reliability_tier AS tier, count(*) AS lines,
       round(100.0 * avg((l.received_date > p.promised_date)::int), 1) AS late_pct,
       round(avg(l.received_date - p.promised_date) FILTER (WHERE l.received_date > p.promised_date), 1) AS avg_days_late
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
JOIN suppliers AS s USING (supplier_id)
WHERE l.received_date IS NOT NULL
GROUP BY s.supplier_id, s.name, s.reliability_tier
ORDER BY late_pct DESC
LIMIT 6;

-- Join po_lines and purchase_orders and d, A CTE
WITH d AS (
  SELECT l.received_date - p.promised_date AS days
  FROM po_lines AS l
  JOIN purchase_orders AS p USING (po_id)
  WHERE l.received_date IS NOT NULL
)
SELECT round(avg(days), 2) AS average,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY days) AS median,
       percentile_cont(0.9) WITHIN GROUP (ORDER BY days) AS p90,
       round(avg(days) FILTER (WHERE days > 0), 1) AS avg_when_late,
       percentile_cont(0.9) WITHIN GROUP (ORDER BY days) FILTER (WHERE days > 0) AS p90_when_late,
       max(days) AS worst
FROM d;

-- Join po_lines and purchase_orders
SELECT CASE WHEN days < 0 THEN '1 early'
            WHEN days = 0 THEN '2 on time'
            WHEN days <= 3 THEN '3 one to 3 days'
            WHEN days <= 7 THEN '4 four to 7 days'
            WHEN days <= 14 THEN '5 eight to 14 days'
            ELSE '6 over 14 days' END AS bucket,
       count(*) AS lines
FROM (SELECT l.received_date - p.promised_date AS days
      FROM po_lines AS l JOIN purchase_orders AS p USING (po_id)
      WHERE l.received_date IS NOT NULL) AS d
GROUP BY 1
ORDER BY 1;

-- Join po_lines and purchase_orders
SELECT date_trunc('quarter', p.promised_date)::date AS quarter,
       round(100.0 * avg((l.received_date > p.promised_date)::int) FILTER (WHERE p.supplier_id = 6), 1) AS orient,
       round(100.0 * avg((l.received_date > p.promised_date)::int) FILTER (WHERE p.supplier_id = 10), 1) AS pacific,
       round(100.0 * avg((l.received_date > p.promised_date)::int) FILTER (WHERE p.supplier_id NOT IN (6, 10)), 1) AS others
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
WHERE l.received_date IS NOT NULL AND p.promised_date <= date '2026-06-30'
GROUP BY 1
ORDER BY 1;

-- Query po_lines
SELECT count(*) AS received_lines,
       count(*) FILTER (WHERE received_qty < ordered_qty) AS short,
       count(*) FILTER (WHERE received_qty > ordered_qty) AS over_delivered,
       sum(ordered_qty - received_qty) FILTER (WHERE received_qty < ordered_qty) AS missing_units,
       round(100.0 * sum(received_qty) / sum(ordered_qty), 1) AS fill_rate
FROM po_lines
WHERE received_qty IS NOT NULL;

-- Join po_lines and purchase_orders
SELECT p.status, count(DISTINCT p.po_id) AS orders, count(*) AS lines,
       count(*) FILTER (WHERE l.received_date IS NULL) AS no_receipt
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
GROUP BY p.status
ORDER BY lines DESC;

-- Join purchase_orders and suppliers
SELECT p.po_id, s.name, p.promised_date,
       date '2026-06-30' - p.promised_date AS days_overdue
FROM purchase_orders AS p
JOIN suppliers AS s USING (supplier_id)
WHERE p.status = 'open' AND p.promised_date < date '2026-06-30' - 45
ORDER BY days_overdue DESC
LIMIT 5;

-- Join po_lines and purchase_orders and products, A CTE
WITH late AS (
  SELECT p.supplier_id,
         percentile_cont(0.9) WITHIN GROUP (ORDER BY l.received_date - p.promised_date) AS p90_late
  FROM po_lines AS l
  JOIN purchase_orders AS p USING (po_id)
  WHERE l.received_date IS NOT NULL
  GROUP BY p.supplier_id
), demand AS (
  SELECT pr.supplier_id, sum(pr.safety_stock) AS safety_units, sum(o.units) / 90.0 AS daily
  FROM products AS pr
  JOIN (SELECT product_id, sum(fulfilled_qty) AS units
        FROM order_lines
        WHERE requested_date > date '2026-06-30' - 90
        GROUP BY product_id) AS o USING (product_id)
  GROUP BY pr.supplier_id
)
SELECT s.name, round(d.safety_units / d.daily, 1) AS safety_days, l.p90_late
FROM suppliers AS s
JOIN late AS l USING (supplier_id)
JOIN demand AS d USING (supplier_id)
ORDER BY l.p90_late - d.safety_units / d.daily DESC
LIMIT 5;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_supplier_scorecard;

-- Create the view v_supplier_scorecard
CREATE VIEW v_supplier_scorecard AS
SELECT s.supplier_id, s.name, s.reliability_tier AS tier, count(*) AS lines,
       round(100.0 * avg((l.received_date > p.promised_date)::int), 1) AS late_pct,
       round(avg(l.received_date - p.promised_date) FILTER (WHERE l.received_date > p.promised_date), 1) AS avg_days_late,
       percentile_cont(0.9) WITHIN GROUP (ORDER BY l.received_date - p.promised_date) AS p90_days,
       round(100.0 * avg((l.received_qty < l.ordered_qty)::int), 1) AS short_pct
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
JOIN suppliers AS s USING (supplier_id)
WHERE l.received_date IS NOT NULL
GROUP BY s.supplier_id, s.name, s.reliability_tier;

-- Query v_supplier_scorecard
SELECT name, tier, late_pct, avg_days_late, p90_days, short_pct
FROM v_supplier_scorecard
ORDER BY late_pct DESC
LIMIT 4;
