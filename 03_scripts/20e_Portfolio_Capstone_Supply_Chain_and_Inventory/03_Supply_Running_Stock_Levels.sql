-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Running Stock Levels
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-running-stock-levels/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS stock_cover, stock_balance;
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

-- Window function sum
SELECT move_ts::date AS day, move_type, qty,
       sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts, move_id) AS balance
FROM clean_stock_moves
WHERE product_id = 150 AND warehouse_id = 1
ORDER BY move_ts, move_id
LIMIT 6;

-- Window function sum
SELECT move_ts::date AS day, qty,
       sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts::date) AS default_frame,
       sum(qty) OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts::date, move_id
                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS rows_frame
FROM clean_stock_moves
WHERE product_id = 150 AND warehouse_id = 1
ORDER BY move_ts, move_id
LIMIT 8;

-- Create the view stock_balance
CREATE VIEW stock_balance AS
SELECT move_id, product_id, warehouse_id, move_ts, move_type, qty, reference,
       sum(qty) OVER (PARTITION BY product_id, warehouse_id
                      ORDER BY move_ts, move_id
                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS balance
FROM clean_stock_moves;

-- Query stock_balance
SELECT count(*) AS moves, count(*) FILTER (WHERE balance < 0) AS below_zero, min(balance) AS lowest
FROM stock_balance;

-- Window function row_number, Join stock_balance and stock_on_hand
SELECT count(*) AS pairs,
       count(*) FILTER (WHERE b.balance = s.on_hand) AS matching
FROM (
  SELECT product_id, warehouse_id, balance,
         row_number() OVER (PARTITION BY product_id, warehouse_id ORDER BY move_ts DESC, move_id DESC) AS rn
  FROM stock_balance
) AS b
JOIN stock_on_hand AS s USING (product_id, warehouse_id)
WHERE b.rn = 1;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS stock_cover, stock_balance;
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

-- LEFT JOIN of generate_series and clean_stock_moves, A CTE
WITH days AS (
  SELECT d::date AS day
  FROM generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS d
),
moved AS (
  SELECT move_ts::date AS day, sum(qty) AS net
  FROM clean_stock_moves
  WHERE product_id = 170 AND warehouse_id = 5
  GROUP BY 1
),
daily AS (
  SELECT d.day, coalesce(m.net, 0) AS net,
         sum(coalesce(m.net, 0)) OVER (ORDER BY d.day) AS on_hand
  FROM days AS d
  LEFT JOIN moved AS m USING (day)
)
SELECT day, net, on_hand
FROM daily
WHERE day BETWEEN date '2026-05-30' AND date '2026-06-08'
ORDER BY day;

-- Group clean_stock_moves
SELECT product_id,
       sum(qty) FILTER (WHERE move_ts < date '2025-07-01') AS jun_30_2025,
       sum(qty) FILTER (WHERE move_ts < date '2026-01-01') AS dec_31_2025,
       sum(qty) AS jun_30_2026
FROM clean_stock_moves
WHERE product_id IN (1, 8, 150, 170, 295)
GROUP BY product_id
ORDER BY product_id;

-- Join generate_series and clean_stock_moves
SELECT d::date - 1 AS month_end, sum(m.qty) AS units
FROM generate_series(date '2025-02-01', date '2026-07-01', interval '1 month') AS d
JOIN clean_stock_moves AS m ON m.move_ts < d
GROUP BY d
ORDER BY d;

-- LEFT JOIN of generate_series and clean_stock_moves, A CTE
WITH days AS (
  SELECT d::date AS day
  FROM generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS d
),
moved AS (
  SELECT move_ts::date AS day, sum(qty) AS net,
         -sum(qty) FILTER (WHERE move_type = 'shipment') AS shipped
  FROM clean_stock_moves
  WHERE product_id = 170 AND warehouse_id = 5
  GROUP BY 1
),
daily AS (
  SELECT d.day, coalesce(m.shipped, 0) AS shipped,
         sum(coalesce(m.net, 0)) OVER (ORDER BY d.day) AS on_hand,
         avg(coalesce(m.shipped, 0)) OVER (ORDER BY d.day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS avg_7,
         avg(coalesce(m.shipped, 0)) OVER (ORDER BY d.day ROWS BETWEEN 27 PRECEDING AND CURRENT ROW) AS avg_28
  FROM days AS d
  LEFT JOIN moved AS m USING (day)
)
SELECT day, shipped, on_hand, round(avg_7, 1) AS avg_7, round(avg_28, 1) AS avg_28,
       round(on_hand / nullif(avg_7, 0), 1) AS cover_7,
       round(on_hand / nullif(avg_28, 0), 1) AS cover_28
FROM daily
WHERE day >= date '2026-06-23'
ORDER BY day;

-- Create the view stock_cover
CREATE VIEW stock_cover AS
WITH shipped AS (
  SELECT product_id, warehouse_id, -sum(qty) / 28.0 AS daily_units
  FROM clean_stock_moves
  WHERE move_type = 'shipment' AND move_ts >= date '2026-06-30' - 27
  GROUP BY product_id, warehouse_id
)
SELECT s.product_id, s.warehouse_id, s.on_hand,
       round(coalesce(d.daily_units, 0), 2) AS daily_units,
       round(s.on_hand / nullif(d.daily_units, 0), 1) AS days_cover
FROM stock_on_hand AS s
LEFT JOIN shipped AS d USING (product_id, warehouse_id);

-- Group stock_cover
SELECT CASE WHEN days_cover IS NULL THEN 'no sales in 28 days'
            WHEN on_hand <= 0 THEN 'empty'
            WHEN days_cover < 7 THEN 'under 7 days'
            WHEN days_cover < 14 THEN '7 to 14 days'
            WHEN days_cover < 30 THEN '14 to 30 days'
            WHEN days_cover < 90 THEN '30 to 90 days'
            ELSE '90 days or more' END AS cover_band,
       count(*) AS pairs, sum(on_hand) AS units,
       round(100.0 * sum(on_hand) / sum(sum(on_hand)) OVER (), 1) AS pct_of_units
FROM stock_cover
GROUP BY 1
ORDER BY min(days_cover);

-- Join clean_stock_moves and products
SELECT category, dec_31, jun_30, round(100.0 * (jun_30 - dec_31) / dec_31) AS change_pct
FROM (
  SELECT p.category,
         round(sum(m.qty * p.unit_cost) FILTER (WHERE m.move_ts < date '2026-01-01')) AS dec_31,
         round(sum(m.qty * p.unit_cost)) AS jun_30
  FROM clean_stock_moves AS m
  JOIN products AS p USING (product_id)
  GROUP BY p.category
) AS v
ORDER BY jun_30 DESC;
