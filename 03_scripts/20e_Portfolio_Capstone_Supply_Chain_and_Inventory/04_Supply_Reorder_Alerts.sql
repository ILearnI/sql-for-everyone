-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Reorder Alerts
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-reorder-alerts/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_reorder_alerts;
DROP VIEW IF EXISTS ledger_checks, stock_on_hand, clean_stock_moves, missing_receipts;

CREATE VIEW missing_receipts AS
WITH r AS (
  SELECT substring(reference FROM 4)::int AS po_id, product_id, warehouse_id, sum(qty) AS q
  FROM stock_moves
  WHERE move_type = 'receipt'
  GROUP BY 1, 2, 3
)
SELECT l.po_id, l.line_no, l.product_id, p.warehouse_id, l.received_qty, l.received_date
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
LEFT JOIN r ON r.po_id = l.po_id AND r.product_id = l.product_id AND r.warehouse_id = p.warehouse_id
WHERE l.received_qty > 0 AND r.q IS NULL;

CREATE VIEW clean_stock_moves AS
SELECT move_id, product_id, warehouse_id, move_ts, move_type, qty, reference, 'ledger' AS source
FROM stock_moves
UNION ALL
SELECT 1000000 + po_id, product_id, warehouse_id, received_date + time '06:00', 'receipt', received_qty, 'PO-' || po_id, 'rebuilt'
FROM missing_receipts;

CREATE VIEW stock_on_hand AS
SELECT product_id, warehouse_id, sum(qty) AS on_hand, max(move_ts)::date AS last_move
FROM clean_stock_moves
GROUP BY product_id, warehouse_id;

-- Join products and suppliers
SELECT p.product_id, p.name, su.lead_time_days AS lead, p.safety_stock AS safety, p.reorder_point,
       p.reorder_point - p.safety_stock AS lead_time_demand,
       round((p.reorder_point - p.safety_stock) / su.lead_time_days::numeric, 1) AS per_day
FROM products AS p
JOIN suppliers AS su USING (supplier_id)
WHERE p.product_id IN (1, 8, 170)
ORDER BY p.product_id;

-- Join stock_moves and stock_on_hand and products, A CTE
WITH raw_stock AS (
  SELECT product_id, sum(qty) AS stock
  FROM stock_moves
  GROUP BY product_id
),
clean_stock AS (
  SELECT product_id, sum(on_hand) AS stock
  FROM stock_on_hand
  GROUP BY product_id
)
SELECT count(*) AS products,
       count(*) FILTER (WHERE r.stock <= p.reorder_point) AS below_raw,
       count(*) FILTER (WHERE c.stock <= p.reorder_point) AS below_clean,
       count(*) FILTER (WHERE c.stock <= p.safety_stock) AS below_safety
FROM products AS p
JOIN raw_stock AS r USING (product_id)
JOIN clean_stock AS c USING (product_id);

-- Join stock_on_hand and order_lines and products, A CTE
WITH s AS (
  SELECT product_id, sum(on_hand) AS stock
  FROM stock_on_hand
  GROUP BY product_id
),
d AS (
  SELECT product_id, sum(fulfilled_qty) / 90.0 AS daily
  FROM order_lines
  WHERE requested_date > date '2026-06-30' - 90
  GROUP BY product_id
)
SELECT p.product_id, p.name, s.stock, p.reorder_point, round(d.daily, 1) AS daily,
       round(s.stock / d.daily, 1) AS days_cover, su.lead_time_days
FROM products AS p
JOIN s USING (product_id)
JOIN d USING (product_id)
JOIN suppliers AS su USING (supplier_id)
WHERE s.stock <= p.reorder_point
ORDER BY days_cover
LIMIT 5;

-- Join po_lines and purchase_orders
SELECT o.status, o.promised_date < date '2026-06-30' AS overdue,
       count(DISTINCT po_id) AS orders, count(*) AS lines, sum(l.ordered_qty) AS units
FROM po_lines AS l
JOIN purchase_orders AS o USING (po_id)
WHERE l.received_qty IS NULL
GROUP BY o.status, o.promised_date < date '2026-06-30'
ORDER BY o.status, overdue;

-- LEFT JOIN of stock_on_hand and po_lines, A CTE
WITH stock AS (
  SELECT product_id, sum(on_hand) AS on_hand
  FROM stock_on_hand
  GROUP BY product_id
),
incoming AS (
  SELECT l.product_id, sum(l.ordered_qty) AS on_order
  FROM po_lines AS l
  JOIN purchase_orders AS o USING (po_id)
  WHERE o.status = 'open' AND l.received_qty IS NULL AND o.promised_date >= date '2026-06-30'
  GROUP BY l.product_id
)
SELECT count(*) FILTER (WHERE s.on_hand <= p.reorder_point) AS below_on_hand,
       count(*) FILTER (WHERE s.on_hand + coalesce(i.on_order, 0) <= p.reorder_point) AS below_position,
       count(*) FILTER (WHERE s.on_hand <= p.reorder_point
                          AND s.on_hand + coalesce(i.on_order, 0) > p.reorder_point) AS false_alerts
FROM products AS p
JOIN stock AS s USING (product_id)
LEFT JOIN incoming AS i USING (product_id);

-- Create the view v_reorder_alerts
CREATE VIEW v_reorder_alerts AS
WITH stock AS (
  SELECT product_id, sum(on_hand) AS on_hand
  FROM stock_on_hand
  GROUP BY product_id
),
incoming AS (
  SELECT l.product_id, sum(l.ordered_qty) AS on_order,
         min(o.promised_date) - date '2026-06-30' AS arrives_in
  FROM po_lines AS l
  JOIN purchase_orders AS o USING (po_id)
  WHERE o.status = 'open' AND l.received_qty IS NULL AND o.promised_date >= date '2026-06-30'
  GROUP BY l.product_id
),
demand AS (
  SELECT product_id, sum(fulfilled_qty) / 90.0 AS daily
  FROM order_lines
  WHERE requested_date > date '2026-06-30' - 90
  GROUP BY product_id
),
late AS (
  SELECT o.supplier_id,
         greatest(0, ceil(percentile_cont(0.9) WITHIN GROUP (ORDER BY l.received_date - o.promised_date)))::int AS p90_late
  FROM po_lines AS l
  JOIN purchase_orders AS o USING (po_id)
  WHERE l.received_date IS NOT NULL
  GROUP BY o.supplier_id
),
x AS (
  SELECT p.product_id, p.name, su.name AS supplier, p.unit_cost, p.reorder_point,
         su.lead_time_days, la.p90_late, s.on_hand,
         coalesce(i.on_order, 0) AS on_order, i.arrives_in, coalesce(d.daily, 0) AS daily
  FROM products AS p
  JOIN suppliers AS su USING (supplier_id)
  JOIN late AS la USING (supplier_id)
  JOIN stock AS s USING (product_id)
  LEFT JOIN incoming AS i USING (product_id)
  LEFT JOIN demand AS d USING (product_id)
)
SELECT product_id, name, supplier, reorder_point, on_hand, on_order,
       on_hand + on_order AS position,
       round(daily, 1) AS daily,
       round(on_hand / nullif(daily, 0), 1) AS days_cover,
       lead_time_days + p90_late AS real_lead,
       round(on_hand / nullif(daily, 0) - (lead_time_days + p90_late), 1) AS margin_days,
       arrives_in,
       CASE WHEN on_hand + on_order <= reorder_point THEN 'order now'
            WHEN on_hand <= reorder_point AND on_hand / nullif(daily, 0) < arrives_in THEN 'expedite'
            WHEN on_hand <= reorder_point THEN 'covered'
            ELSE 'ok' END AS status,
       CASE WHEN on_hand + on_order <= reorder_point
            THEN reorder_point + ceil(daily * 30)::int - on_hand - on_order
            ELSE 0 END AS suggested_qty,
       unit_cost
FROM x;

-- Query v_reorder_alerts
SELECT product_id, name, on_hand, on_order, arrives_in, days_cover, real_lead, margin_days, status
FROM v_reorder_alerts
WHERE status IN ('order now', 'expedite')
ORDER BY margin_days;

-- Query v_reorder_alerts
SELECT product_id, name, reorder_point, on_hand, on_order, suggested_qty,
       on_hand + on_order + suggested_qty AS position_after
FROM v_reorder_alerts
WHERE status = 'order now'
ORDER BY margin_days;

-- Group v_reorder_alerts
SELECT status, count(*) AS products, sum(suggested_qty) AS units,
       round(sum(suggested_qty * unit_cost)) AS cost
FROM v_reorder_alerts
GROUP BY status
ORDER BY products;

-- Query v_reorder_alerts
SELECT product_id, name, supplier, on_hand, reorder_point, days_cover, real_lead, margin_days, arrives_in
FROM v_reorder_alerts
WHERE status = 'ok' AND margin_days < 0
ORDER BY margin_days;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_reorder_alerts;
DROP VIEW IF EXISTS ledger_checks, stock_on_hand, clean_stock_moves, missing_receipts;

CREATE VIEW missing_receipts AS
WITH r AS (
  SELECT substring(reference FROM 4)::int AS po_id, product_id, warehouse_id, sum(qty) AS q
  FROM stock_moves
  WHERE move_type = 'receipt'
  GROUP BY 1, 2, 3
)
SELECT l.po_id, l.line_no, l.product_id, p.warehouse_id, l.received_qty, l.received_date
FROM po_lines AS l
JOIN purchase_orders AS p USING (po_id)
LEFT JOIN r ON r.po_id = l.po_id AND r.product_id = l.product_id AND r.warehouse_id = p.warehouse_id
WHERE l.received_qty > 0 AND r.q IS NULL;

CREATE VIEW clean_stock_moves AS
SELECT move_id, product_id, warehouse_id, move_ts, move_type, qty, reference, 'ledger' AS source
FROM stock_moves
UNION ALL
SELECT 1000000 + po_id, product_id, warehouse_id, received_date + time '06:00', 'receipt', received_qty, 'PO-' || po_id, 'rebuilt'
FROM missing_receipts;

CREATE VIEW stock_on_hand AS
SELECT product_id, warehouse_id, sum(qty) AS on_hand, max(move_ts)::date AS last_move
FROM clean_stock_moves
GROUP BY product_id, warehouse_id;

CREATE VIEW v_reorder_alerts AS
WITH stock AS (
  SELECT product_id, sum(on_hand) AS on_hand
  FROM stock_on_hand
  GROUP BY product_id
),
incoming AS (
  SELECT l.product_id, sum(l.ordered_qty) AS on_order,
         min(o.promised_date) - date '2026-06-30' AS arrives_in
  FROM po_lines AS l
  JOIN purchase_orders AS o USING (po_id)
  WHERE o.status = 'open' AND l.received_qty IS NULL AND o.promised_date >= date '2026-06-30'
  GROUP BY l.product_id
),
demand AS (
  SELECT product_id, sum(fulfilled_qty) / 90.0 AS daily
  FROM order_lines
  WHERE requested_date > date '2026-06-30' - 90
  GROUP BY product_id
),
late AS (
  SELECT o.supplier_id,
         greatest(0, ceil(percentile_cont(0.9) WITHIN GROUP (ORDER BY l.received_date - o.promised_date)))::int AS p90_late
  FROM po_lines AS l
  JOIN purchase_orders AS o USING (po_id)
  WHERE l.received_date IS NOT NULL
  GROUP BY o.supplier_id
),
x AS (
  SELECT p.product_id, p.name, su.name AS supplier, p.unit_cost, p.reorder_point,
         su.lead_time_days, la.p90_late, s.on_hand,
         coalesce(i.on_order, 0) AS on_order, i.arrives_in, coalesce(d.daily, 0) AS daily
  FROM products AS p
  JOIN suppliers AS su USING (supplier_id)
  JOIN late AS la USING (supplier_id)
  JOIN stock AS s USING (product_id)
  LEFT JOIN incoming AS i USING (product_id)
  LEFT JOIN demand AS d USING (product_id)
)
SELECT product_id, name, supplier, reorder_point, on_hand, on_order,
       on_hand + on_order AS position,
       round(daily, 1) AS daily,
       round(on_hand / nullif(daily, 0), 1) AS days_cover,
       lead_time_days + p90_late AS real_lead,
       round(on_hand / nullif(daily, 0) - (lead_time_days + p90_late), 1) AS margin_days,
       arrives_in,
       CASE WHEN on_hand + on_order <= reorder_point THEN 'order now'
            WHEN on_hand <= reorder_point AND on_hand / nullif(daily, 0) < arrives_in THEN 'expedite'
            WHEN on_hand <= reorder_point THEN 'covered'
            ELSE 'ok' END AS status,
       CASE WHEN on_hand + on_order <= reorder_point
            THEN reorder_point + ceil(daily * 30)::int - on_hand - on_order
            ELSE 0 END AS suggested_qty,
       unit_cost
FROM x;

-- Window function row_number, LEFT JOIN of order_lines and sales_orders
WITH wd AS (
  SELECT l.product_id, o.warehouse_id, sum(l.fulfilled_qty) / 90.0 AS daily
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  WHERE l.requested_date > date '2026-06-30' - 90
  GROUP BY l.product_id, o.warehouse_id
),
r AS (
  SELECT a.product_id, a.name, w.name AS warehouse, s.on_hand, round(coalesce(d.daily, 0), 2) AS daily,
         round(s.on_hand / nullif(d.daily, 0), 1) AS days_cover,
         row_number() OVER (PARTITION BY a.product_id ORDER BY s.on_hand / nullif(d.daily, 0) NULLS LAST) AS rn
  FROM v_reorder_alerts AS a
  JOIN stock_on_hand AS s USING (product_id)
  JOIN warehouses AS w USING (warehouse_id)
  LEFT JOIN wd AS d USING (product_id, warehouse_id)
  WHERE a.status = 'order now'
)
SELECT product_id, name, warehouse, on_hand, daily, days_cover
FROM r
WHERE rn = 1
ORDER BY days_cover, product_id;

-- Join stock_moves and v_reorder_alerts, A query with NOT EXISTS
SELECT m.reference, m.product_id, -m.qty AS on_the_road, a.on_hand, a.reorder_point, a.status
FROM stock_moves AS m
JOIN v_reorder_alerts AS a USING (product_id)
WHERE m.move_type = 'transfer_out'
  AND NOT EXISTS (SELECT 1 FROM stock_moves AS i WHERE i.move_type = 'transfer_in' AND i.reference = m.reference)
ORDER BY m.reference;
