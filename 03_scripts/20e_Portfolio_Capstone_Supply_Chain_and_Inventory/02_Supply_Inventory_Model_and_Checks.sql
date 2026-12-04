-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Inventory Model and Checks
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-inventory-model-and-checks/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Group stock_moves
SELECT move_type, count(*) AS moves, sum(qty) AS net_units, min(qty) AS smallest, max(qty) AS largest
FROM stock_moves
GROUP BY move_type
ORDER BY move_type;

-- Group stock_moves
SELECT split_part(reference, '-', 1) AS reason, count(*) AS moves, sum(qty) AS net_units
FROM stock_moves
WHERE move_type = 'adjustment'
GROUP BY 1
ORDER BY 1;

-- A subquery on stock_moves
SELECT (SELECT -sum(qty) FROM stock_moves WHERE move_type = 'shipment') AS shipped_in_ledger,
       (SELECT sum(fulfilled_qty) FROM order_lines) AS fulfilled_on_orders;

-- A subquery on stock_moves
SELECT (SELECT sum(qty) FROM stock_moves WHERE move_type = 'receipt') AS received_in_ledger,
       (SELECT sum(received_qty) FROM po_lines) AS received_on_po_lines,
       (SELECT sum(received_qty) FROM po_lines) - (SELECT sum(qty) FROM stock_moves WHERE move_type = 'receipt') AS gap;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS ledger_checks, stock_on_hand, clean_stock_moves, missing_receipts;

-- Create the view missing_receipts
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

-- Query missing_receipts
SELECT *
FROM missing_receipts
ORDER BY po_id;

-- Window function sum, A CTE
WITH run AS (
  SELECT product_id, warehouse_id, move_ts,
         sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts, move_id) AS balance
  FROM stock_moves
)
SELECT product_id, warehouse_id, min(balance) AS lowest,
       min(move_ts)::date AS first_negative
FROM run
WHERE balance < 0
GROUP BY product_id, warehouse_id
ORDER BY lowest, product_id;

-- Create the view clean_stock_moves
CREATE VIEW clean_stock_moves AS
SELECT move_id, product_id, warehouse_id, move_ts, move_type, qty, reference, 'ledger' AS source
FROM stock_moves
UNION ALL
SELECT 1000000 + po_id, product_id, warehouse_id, received_date + time '06:00', 'receipt', received_qty, 'PO-' || po_id, 'rebuilt'
FROM missing_receipts;

-- Window function sum, UNION ALL of two queries
WITH raw AS (
  SELECT product_id, warehouse_id,
         sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts, move_id) AS balance
  FROM stock_moves
),
fixed AS (
  SELECT product_id, warehouse_id,
         sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts, move_id) AS balance
  FROM clean_stock_moves
)
SELECT 'stock_moves' AS source,
       count(DISTINCT (product_id, warehouse_id)) FILTER (WHERE balance < 0) AS pairs_below_zero,
       min(balance) AS lowest
FROM raw
UNION ALL
SELECT 'clean_stock_moves', count(DISTINCT (product_id, warehouse_id)) FILTER (WHERE balance < 0), min(balance)
FROM fixed;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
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

-- Create the view stock_on_hand
CREATE VIEW stock_on_hand AS
SELECT product_id, warehouse_id, sum(qty) AS on_hand, max(move_ts)::date AS last_move
FROM clean_stock_moves
GROUP BY product_id, warehouse_id;

-- A subquery on stock_moves
SELECT w.name, w.capacity_units,
       (SELECT sum(qty) FROM stock_moves AS s WHERE s.warehouse_id = w.warehouse_id) AS raw_on_hand,
       (SELECT sum(on_hand) FROM stock_on_hand AS s WHERE s.warehouse_id = w.warehouse_id) AS clean_on_hand
FROM warehouses AS w
ORDER BY w.warehouse_id;

-- Join clean_stock_moves and products and warehouses
SELECT w.name,
       sum(-m.qty) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0) AS units_lost,
       round(sum(-m.qty * p.unit_cost) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0)) AS cost_lost,
       round(100.0 * sum(-m.qty) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0)
             / sum(-m.qty) FILTER (WHERE m.move_type = 'shipment'), 2) AS pct_of_shipped
FROM clean_stock_moves AS m
JOIN products AS p USING (product_id)
JOIN warehouses AS w USING (warehouse_id)
GROUP BY w.name
ORDER BY cost_lost DESC;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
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

-- Create the view ledger_checks
CREATE VIEW ledger_checks AS
SELECT check_no, check_name, expected, actual,
       CASE WHEN expected = actual THEN 'pass' ELSE 'FAIL' END AS result
FROM (
  SELECT 1 AS check_no, 'shipments = fulfilled units' AS check_name,
         (SELECT sum(fulfilled_qty) FROM order_lines)::numeric AS expected,
         (SELECT -sum(qty) FROM clean_stock_moves WHERE move_type = 'shipment') AS actual
  UNION ALL
  SELECT 2, 'receipts = received units on PO lines',
         (SELECT sum(received_qty) FROM po_lines),
         (SELECT sum(qty) FROM clean_stock_moves WHERE move_type = 'receipt')
  UNION ALL
  SELECT 3, 'received PO lines without a receipt', 0,
         (SELECT count(*) FROM po_lines AS l JOIN purchase_orders AS p USING (po_id)
          WHERE l.received_qty > 0
            AND NOT EXISTS (SELECT 1 FROM clean_stock_moves AS m
                            WHERE m.move_type = 'receipt' AND m.reference = 'PO-' || l.po_id
                              AND m.product_id = l.product_id AND m.warehouse_id = p.warehouse_id))
  UNION ALL
  SELECT 4, 'moves with the wrong sign', 0,
         (SELECT count(*) FROM clean_stock_moves
          WHERE (move_type IN ('receipt', 'return', 'transfer_in') AND qty <= 0)
             OR (move_type IN ('shipment', 'transfer_out') AND qty >= 0))
  UNION ALL
  SELECT 5, 'duplicate moves', 0,
         (SELECT count(*) - count(DISTINCT (product_id, warehouse_id, move_ts, move_type, qty, reference)) FROM clean_stock_moves)
  UNION ALL
  SELECT 6, 'moves with an unknown product', 0,
         (SELECT count(*) FROM clean_stock_moves AS m LEFT JOIN products AS p USING (product_id) WHERE p.product_id IS NULL)
  UNION ALL
  SELECT 7, 'moves with an unknown warehouse', 0,
         (SELECT count(*) FROM clean_stock_moves AS m LEFT JOIN warehouses AS w USING (warehouse_id) WHERE w.warehouse_id IS NULL)
  UNION ALL
  SELECT 8, 'shipments without an order line', 0,
         (SELECT count(*) FROM clean_stock_moves AS m
          WHERE m.move_type = 'shipment'
            AND NOT EXISTS (SELECT 1 FROM order_lines AS l
                            WHERE 'SO-' || l.order_id = m.reference AND l.product_id = m.product_id))
  UNION ALL
  SELECT 9, 'pairs that ever went below zero', 0,
         (SELECT count(DISTINCT (product_id, warehouse_id)) FROM (
            SELECT product_id, warehouse_id,
                   sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts, move_id) AS balance
            FROM clean_stock_moves) AS r
          WHERE balance < 0)
  UNION ALL
  SELECT 10, 'pairs below zero today', 0,
         (SELECT count(*) FROM stock_on_hand WHERE on_hand < 0)
  UNION ALL
  SELECT 11, 'transfers still in transit (known)', 5,
         (SELECT count(*) FROM (SELECT reference FROM clean_stock_moves
                                WHERE move_type IN ('transfer_in', 'transfer_out')
                                GROUP BY reference HAVING count(*) <> 2) AS t)
) AS c;

-- Query ledger_checks
SELECT *
FROM ledger_checks
ORDER BY check_no;
