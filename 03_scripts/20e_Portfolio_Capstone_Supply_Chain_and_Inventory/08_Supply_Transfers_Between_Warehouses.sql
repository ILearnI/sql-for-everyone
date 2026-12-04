-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Transfers Between Warehouses
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-transfers-between-warehouses/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Query stock_moves
SELECT move_id, move_ts, warehouse_id, move_type, qty, reference
FROM stock_moves
WHERE reference IN ('TR-00001', 'TR-00002')
ORDER BY reference, move_ts;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_transfers;

-- Create the view v_transfers
CREATE VIEW v_transfers AS
WITH sent AS (
  SELECT reference, product_id, warehouse_id AS from_wh, move_ts AS sent_ts, -qty AS sent_qty
  FROM stock_moves
  WHERE move_type = 'transfer_out'
), got AS (
  SELECT reference, product_id, warehouse_id AS to_wh, move_ts AS received_ts, qty AS received_qty
  FROM stock_moves
  WHERE move_type = 'transfer_in'
)
SELECT s.reference, s.product_id, s.from_wh, g.to_wh, s.sent_ts, g.received_ts, s.sent_qty, g.received_qty,
       g.received_ts::date - s.sent_ts::date AS days_in_transit
FROM sent AS s
LEFT JOIN got AS g USING (reference, product_id);

-- Group v_transfers
SELECT days_in_transit AS days, count(*) AS transfers, sum(received_qty) AS units,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS share_pct
FROM v_transfers
WHERE received_ts IS NOT NULL
GROUP BY days_in_transit
ORDER BY days_in_transit;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_transfers;
CREATE VIEW v_transfers AS
WITH sent AS (
  SELECT reference, product_id, warehouse_id AS from_wh, move_ts AS sent_ts, -qty AS sent_qty
  FROM stock_moves
  WHERE move_type = 'transfer_out'
), got AS (
  SELECT reference, product_id, warehouse_id AS to_wh, move_ts AS received_ts, qty AS received_qty
  FROM stock_moves
  WHERE move_type = 'transfer_in'
)
SELECT s.reference, s.product_id, s.from_wh, g.to_wh, s.sent_ts, g.received_ts, s.sent_qty, g.received_qty,
       g.received_ts::date - s.sent_ts::date AS days_in_transit
FROM sent AS s
LEFT JOIN got AS g USING (reference, product_id);

-- Query v_transfers
SELECT count(*) AS sent,
       count(received_ts) AS arrived,
       count(*) - count(received_ts) AS in_transit,
       count(*) FILTER (WHERE received_qty < sent_qty) AS short,
       count(*) FILTER (WHERE received_qty > sent_qty) AS over,
       count(*) FILTER (WHERE received_ts IS NULL
                          AND sent_ts < timestamp '2026-06-30' - interval '4 days') AS overdue
FROM v_transfers;

-- Window function sum, Join v_transfers and products
SELECT t.reference, t.product_id, p.name, t.from_wh, t.sent_qty AS units,
       date '2026-06-30' - t.sent_ts::date AS days_out,
       sum(t.sent_qty) OVER () AS total_units
FROM v_transfers AS t
JOIN products AS p USING (product_id)
WHERE t.received_ts IS NULL
ORDER BY t.sent_ts;

-- Group v_transfers
SELECT from_wh,
       sum(received_qty) FILTER (WHERE to_wh = 1) AS to_1,
       sum(received_qty) FILTER (WHERE to_wh = 2) AS to_2,
       sum(received_qty) FILTER (WHERE to_wh = 3) AS to_3,
       sum(received_qty) FILTER (WHERE to_wh = 4) AS to_4,
       sum(received_qty) FILTER (WHERE to_wh = 5) AS to_5,
       sum(received_qty) FILTER (WHERE to_wh = 6) AS to_6,
       sum(received_qty) AS total_out
FROM v_transfers
WHERE received_ts IS NOT NULL
GROUP BY from_wh
ORDER BY from_wh;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_transfer_plan, v_wh_cover, v_transfers, v_reorder_alerts;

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

CREATE VIEW v_transfers AS
WITH sent AS (
  SELECT reference, product_id, warehouse_id AS from_wh, move_ts AS sent_ts, -qty AS sent_qty
  FROM stock_moves
  WHERE move_type = 'transfer_out'
), got AS (
  SELECT reference, product_id, warehouse_id AS to_wh, move_ts AS received_ts, qty AS received_qty
  FROM stock_moves
  WHERE move_type = 'transfer_in'
)
SELECT s.reference, s.product_id, s.from_wh, g.to_wh, s.sent_ts, g.received_ts, s.sent_qty, g.received_qty,
       g.received_ts::date - s.sent_ts::date AS days_in_transit
FROM sent AS s
LEFT JOIN got AS g USING (reference, product_id);

-- Create the view v_wh_cover
CREATE VIEW v_wh_cover AS
WITH d AS (
  SELECT l.product_id, o.warehouse_id, sum(l.requested_qty) / 90.0 AS daily
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  WHERE l.requested_date > date '2026-06-30' - 90
  GROUP BY l.product_id, o.warehouse_id
)
SELECT s.product_id, s.warehouse_id, s.on_hand, coalesce(d.daily, 0) AS daily,
       round(s.on_hand / nullif(d.daily, 0), 1) AS days_cover
FROM stock_on_hand AS s
LEFT JOIN d USING (product_id, warehouse_id);

-- Join v_wh_cover and warehouses
SELECT w.name, sum(c.on_hand) AS units,
       round(100.0 * sum(c.on_hand) / max(w.capacity_units)) AS capacity_pct,
       round(sum(c.on_hand) / sum(c.daily)) AS days_cover,
       count(*) FILTER (WHERE c.days_cover < 20) AS short_pairs,
       count(*) FILTER (WHERE c.days_cover > 120) AS heavy_pairs
FROM v_wh_cover AS c
JOIN warehouses AS w USING (warehouse_id)
GROUP BY w.name
ORDER BY days_cover;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_transfer_plan, v_wh_cover, v_transfers, v_reorder_alerts;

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

CREATE VIEW v_transfers AS
WITH sent AS (
  SELECT reference, product_id, warehouse_id AS from_wh, move_ts AS sent_ts, -qty AS sent_qty
  FROM stock_moves
  WHERE move_type = 'transfer_out'
), got AS (
  SELECT reference, product_id, warehouse_id AS to_wh, move_ts AS received_ts, qty AS received_qty
  FROM stock_moves
  WHERE move_type = 'transfer_in'
)
SELECT s.reference, s.product_id, s.from_wh, g.to_wh, s.sent_ts, g.received_ts, s.sent_qty, g.received_qty,
       g.received_ts::date - s.sent_ts::date AS days_in_transit
FROM sent AS s
LEFT JOIN got AS g USING (reference, product_id);

CREATE VIEW v_wh_cover AS
WITH d AS (
  SELECT l.product_id, o.warehouse_id, sum(l.requested_qty) / 90.0 AS daily
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  WHERE l.requested_date > date '2026-06-30' - 90
  GROUP BY l.product_id, o.warehouse_id
)
SELECT s.product_id, s.warehouse_id, s.on_hand, coalesce(d.daily, 0) AS daily,
       round(s.on_hand / nullif(d.daily, 0), 1) AS days_cover
FROM stock_on_hand AS s
LEFT JOIN d USING (product_id, warehouse_id);

-- Create the view v_transfer_plan
CREATE VIEW v_transfer_plan AS
WITH ranked AS (
  SELECT *,
         row_number() OVER (PARTITION BY product_id ORDER BY days_cover, warehouse_id) AS lowest,
         row_number() OVER (PARTITION BY product_id ORDER BY days_cover DESC, warehouse_id) AS highest
  FROM v_wh_cover
  WHERE daily > 0
)
SELECT s.product_id, s.warehouse_id AS to_wh, d.warehouse_id AS from_wh,
       s.on_hand AS to_stock, s.days_cover AS to_cover, d.on_hand AS from_stock, d.days_cover AS from_cover,
       least(ceil(s.daily * 45) - s.on_hand, d.on_hand - ceil(d.daily * 90))::int AS qty
FROM ranked AS s
JOIN ranked AS d ON d.product_id = s.product_id AND d.warehouse_id <> s.warehouse_id
WHERE s.lowest = 1 AND d.highest = 1
  AND s.days_cover < 20 AND d.days_cover > 120;

-- Window function sum, Join v_transfer_plan and products
SELECT t.product_id, p.name, t.from_wh, t.from_cover, t.to_wh, t.to_cover, t.qty,
       sum(t.qty) OVER () AS plan_units
FROM v_transfer_plan AS t
JOIN products AS p USING (product_id)
ORDER BY t.qty DESC, t.product_id
LIMIT 5;

-- LEFT JOIN of po_lines and purchase_orders, A CTE
WITH po_time AS (
  SELECT l.product_id, avg(l.received_date - po.order_date) AS po_days
  FROM po_lines AS l
  JOIN purchase_orders AS po USING (po_id)
  WHERE l.received_date IS NOT NULL
  GROUP BY l.product_id
), lost AS (
  SELECT l.product_id, o.warehouse_id, sum((l.requested_qty - l.fulfilled_qty) * l.unit_price) AS lost_value
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  WHERE l.requested_date > date '2026-06-30' - 90
  GROUP BY l.product_id, o.warehouse_id
)
SELECT count(*) AS transfers, sum(t.qty) AS units,
       round(sum(6 + 0.25 * t.qty)) AS freight,
       round(sum(t.qty * p.unit_cost)) AS po_cost,
       round(avg(pt.po_days), 1) AS po_days,
       round(sum(ls.lost_value)) AS lost_90d
FROM v_transfer_plan AS t
JOIN products AS p USING (product_id)
JOIN po_time AS pt USING (product_id)
LEFT JOIN lost AS ls ON ls.product_id = t.product_id AND ls.warehouse_id = t.to_wh;
