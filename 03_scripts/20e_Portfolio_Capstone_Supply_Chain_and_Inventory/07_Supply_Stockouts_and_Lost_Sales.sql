-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Stockouts and Lost Sales
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-stockouts-and-lost-sales/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_stockouts, v_lost_sales, stock_balance, v_reorder_alerts;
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

CREATE VIEW stock_balance AS
SELECT move_id, product_id, warehouse_id, move_ts, move_type, qty, reference,
       sum(qty) OVER (PARTITION BY product_id, warehouse_id
                      ORDER BY move_ts, move_id
                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS balance
FROM clean_stock_moves;

-- Query order_lines
SELECT count(*) AS lines,
       count(*) FILTER (WHERE fulfilled_qty < requested_qty) AS short_lines,
       round(100.0 * sum(fulfilled_qty) / sum(requested_qty), 1) AS units_pct,
       round(100.0 * sum(fulfilled_qty * unit_price) / sum(requested_qty * unit_price), 1) AS value_pct,
       round(sum((requested_qty - fulfilled_qty) * unit_price)) AS lost_value
FROM order_lines;

-- Create the view v_lost_sales
CREATE VIEW v_lost_sales AS
SELECT l.order_id, l.line_no, l.product_id, o.warehouse_id, l.requested_date AS day,
       l.requested_qty - l.fulfilled_qty AS lost_units,
       (l.requested_qty - l.fulfilled_qty) * l.unit_price AS lost_value
FROM order_lines AS l
JOIN sales_orders AS o USING (order_id)
WHERE l.fulfilled_qty < l.requested_qty;

-- Window function row_number, A CTE
WITH last_move AS (
  SELECT product_id, warehouse_id, move_ts::date AS day, balance,
         row_number() OVER (PARTITION BY product_id, warehouse_id, move_ts::date
                            ORDER BY move_ts DESC, move_id DESC) AS rn
  FROM stock_balance
)
SELECT count(*) AS days_with_moves,
       count(*) FILTER (WHERE balance <= 0) AS ended_empty
FROM last_move
WHERE rn = 1;

-- LEFT JOIN of v_lost_sales and clean_stock_moves, A CTE
WITH lost_days AS (
  SELECT DISTINCT product_id, warehouse_id, day
  FROM v_lost_sales
),
move_days AS (
  SELECT DISTINCT product_id, warehouse_id, move_ts::date AS day
  FROM clean_stock_moves
)
SELECT count(*) AS stockout_days,
       count(*) FILTER (WHERE m.day IS NULL) AS silent_days
FROM lost_days AS d
LEFT JOIN move_days AS m USING (product_id, warehouse_id, day);

-- LEFT JOIN of generate_series and clean_stock_moves, A CTE
WITH cal AS (
  SELECT g.d::date AS day
  FROM generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS g(d)
),
net AS (
  SELECT move_ts::date AS day, sum(qty) AS moved
  FROM clean_stock_moves
  WHERE product_id = 170 AND warehouse_id = 5
  GROUP BY move_ts::date
),
daily AS (
  SELECT c.day, coalesce(n.moved, 0) AS moved,
         sum(coalesce(n.moved, 0)) OVER (ORDER BY c.day) AS balance
  FROM cal AS c
  LEFT JOIN net AS n USING (day)
)
SELECT day, moved, balance, balance <= 0 AS empty
FROM daily
WHERE day BETWEEN date '2026-05-26' AND date '2026-06-06'
ORDER BY day;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_stockouts, v_lost_sales, stock_balance, v_reorder_alerts;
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

CREATE VIEW v_lost_sales AS
SELECT l.order_id, l.line_no, l.product_id, o.warehouse_id, l.requested_date AS day,
       l.requested_qty - l.fulfilled_qty AS lost_units,
       (l.requested_qty - l.fulfilled_qty) * l.unit_price AS lost_value
FROM order_lines AS l
JOIN sales_orders AS o USING (order_id)
WHERE l.fulfilled_qty < l.requested_qty;

-- Window function row_number, LEFT JOIN of generate_series and clean_stock_moves
WITH cal AS (
  SELECT g.d::date AS day
  FROM generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS g(d)
),
net AS (
  SELECT move_ts::date AS day, sum(qty) AS moved
  FROM clean_stock_moves
  WHERE product_id = 170 AND warehouse_id = 5
  GROUP BY move_ts::date
),
daily AS (
  SELECT c.day, coalesce(n.moved, 0) AS moved,
         sum(coalesce(n.moved, 0)) OVER (ORDER BY c.day) AS balance
  FROM cal AS c
  LEFT JOIN net AS n USING (day)
)
SELECT min(day) AS first_day, max(day) AS last_day, count(*) AS days, grp
FROM (SELECT day, day - (row_number() OVER (ORDER BY day))::int AS grp
      FROM daily
      WHERE balance <= 0) AS e
GROUP BY grp
ORDER BY first_day;

-- Create the view v_stockouts
CREATE VIEW v_stockouts AS
WITH net AS (
  SELECT product_id, warehouse_id, move_ts::date AS day, sum(qty) AS moved
  FROM clean_stock_moves
  GROUP BY product_id, warehouse_id, move_ts::date
),
cal AS (
  SELECT n.product_id, n.warehouse_id, g.d::date AS day
  FROM (SELECT product_id, warehouse_id, min(day) AS first_day
        FROM net
        GROUP BY product_id, warehouse_id) AS n
  CROSS JOIN generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS g(d)
  WHERE g.d::date >= n.first_day
),
daily AS (
  SELECT c.product_id, c.warehouse_id, c.day,
         sum(coalesce(n.moved, 0)) OVER (PARTITION BY c.product_id, c.warehouse_id ORDER BY c.day) AS balance
  FROM cal AS c
  LEFT JOIN net AS n USING (product_id, warehouse_id, day)
),
islands AS (
  SELECT product_id, warehouse_id, min(day) AS first_day, max(day) AS last_day, count(*) AS days
  FROM (SELECT product_id, warehouse_id, day,
               day - (row_number() OVER (PARTITION BY product_id, warehouse_id ORDER BY day))::int AS grp
        FROM daily
        WHERE balance <= 0) AS e
  GROUP BY product_id, warehouse_id, grp
)
SELECT i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days,
       count(v.order_id) AS short_lines,
       coalesce(sum(v.lost_units), 0) AS lost_units,
       coalesce(sum(v.lost_value), 0) AS lost_value,
       i.last_day = date '2026-06-30' AS still_empty
FROM islands AS i
LEFT JOIN v_lost_sales AS v ON v.product_id = i.product_id AND v.warehouse_id = i.warehouse_id
                           AND v.day BETWEEN i.first_day AND i.last_day
GROUP BY i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days;

-- Query v_stockouts
SELECT count(*) AS islands,
       count(*) FILTER (WHERE lost_value > 0) AS costly,
       count(*) FILTER (WHERE still_empty) AS empty_today,
       round(avg(days), 1) AS avg_days,
       round(sum(lost_value)) AS lost_value
FROM v_stockouts;

-- Join v_stockouts and products and warehouses
SELECT s.product_id, p.name, w.name AS warehouse, s.first_day, s.days, s.short_lines, round(s.lost_value) AS lost_value
FROM v_stockouts AS s
JOIN products AS p USING (product_id)
JOIN warehouses AS w USING (warehouse_id)
WHERE s.lost_value >= 1000
ORDER BY s.days DESC
LIMIT 5;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_stockouts, v_lost_sales, stock_balance, v_reorder_alerts;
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

CREATE VIEW v_lost_sales AS
SELECT l.order_id, l.line_no, l.product_id, o.warehouse_id, l.requested_date AS day,
       l.requested_qty - l.fulfilled_qty AS lost_units,
       (l.requested_qty - l.fulfilled_qty) * l.unit_price AS lost_value
FROM order_lines AS l
JOIN sales_orders AS o USING (order_id)
WHERE l.fulfilled_qty < l.requested_qty;

CREATE VIEW v_stockouts AS
WITH net AS (
  SELECT product_id, warehouse_id, move_ts::date AS day, sum(qty) AS moved
  FROM clean_stock_moves
  GROUP BY product_id, warehouse_id, move_ts::date
),
cal AS (
  SELECT n.product_id, n.warehouse_id, g.d::date AS day
  FROM (SELECT product_id, warehouse_id, min(day) AS first_day
        FROM net
        GROUP BY product_id, warehouse_id) AS n
  CROSS JOIN generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS g(d)
  WHERE g.d::date >= n.first_day
),
daily AS (
  SELECT c.product_id, c.warehouse_id, c.day,
         sum(coalesce(n.moved, 0)) OVER (PARTITION BY c.product_id, c.warehouse_id ORDER BY c.day) AS balance
  FROM cal AS c
  LEFT JOIN net AS n USING (product_id, warehouse_id, day)
),
islands AS (
  SELECT product_id, warehouse_id, min(day) AS first_day, max(day) AS last_day, count(*) AS days
  FROM (SELECT product_id, warehouse_id, day,
               day - (row_number() OVER (PARTITION BY product_id, warehouse_id ORDER BY day))::int AS grp
        FROM daily
        WHERE balance <= 0) AS e
  GROUP BY product_id, warehouse_id, grp
)
SELECT i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days,
       count(v.order_id) AS short_lines,
       coalesce(sum(v.lost_units), 0) AS lost_units,
       coalesce(sum(v.lost_value), 0) AS lost_value,
       i.last_day = date '2026-06-30' AS still_empty
FROM islands AS i
LEFT JOIN v_lost_sales AS v ON v.product_id = i.product_id AND v.warehouse_id = i.warehouse_id
                           AND v.day BETWEEN i.first_day AND i.last_day
GROUP BY i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days;

-- Join order_lines and sales_orders and v_lost_sales, A CTE
WITH req AS (
  SELECT o.warehouse_id, sum(l.requested_qty * l.unit_price) AS requested
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  GROUP BY o.warehouse_id
),
lost AS (
  SELECT warehouse_id, count(*) AS short_lines, sum(lost_value) AS lost
  FROM v_lost_sales
  GROUP BY warehouse_id
)
SELECT w.name AS warehouse, short_lines, round(lost) AS lost_value,
       round(100 * lost / requested, 1) AS lost_pct
FROM warehouses AS w
JOIN lost USING (warehouse_id)
JOIN req USING (warehouse_id)
ORDER BY lost DESC;

-- Window function sum, Join order_lines and products and v_lost_sales
WITH req AS (
  SELECT p.category, sum(l.requested_qty * l.unit_price) AS requested
  FROM order_lines AS l
  JOIN products AS p USING (product_id)
  GROUP BY p.category
),
lost AS (
  SELECT p.category, sum(v.lost_value) AS lost
  FROM v_lost_sales AS v
  JOIN products AS p USING (product_id)
  GROUP BY p.category
)
SELECT category, round(lost) AS lost_value, round(100 * lost / requested, 1) AS lost_pct,
       round(100 * lost / sum(lost) OVER (), 1) AS share
FROM lost
JOIN req USING (category)
ORDER BY lost DESC;

-- Join order_lines and v_lost_sales and lost, A CTE
WITH req AS (
  SELECT date_trunc('month', requested_date)::date AS month, sum(requested_qty * unit_price) AS requested
  FROM order_lines
  GROUP BY 1
),
lost AS (
  SELECT date_trunc('month', day)::date AS month, sum(lost_value) AS lost
  FROM v_lost_sales
  GROUP BY 1
)
SELECT to_char(month, 'YYYY-MM') AS month, round(lost) AS lost_value,
       round(100 * lost / requested, 1) AS lost_pct
FROM lost
JOIN req USING (month)
ORDER BY month;

-- Window function sum, row_number, Join v_lost_sales and p and r
WITH p AS (
  SELECT product_id, sum(lost_value) AS lost
  FROM v_lost_sales
  GROUP BY product_id
),
r AS (
  SELECT product_id, lost,
         sum(lost) OVER (ORDER BY lost DESC, product_id) AS running,
         sum(lost) OVER () AS total,
         row_number() OVER (ORDER BY lost DESC, product_id) AS rank
  FROM p
)
SELECT rank, product_id, pr.name, round(lost) AS lost_value,
       round(100 * running / total, 1) AS cum_pct
FROM r
JOIN products AS pr USING (product_id)
ORDER BY rank
LIMIT 10;

-- Join v_lost_sales and products and order_lines, A CTE
WITH lost AS (
  SELECT v.product_id, sum(v.lost_value - v.lost_units * p.unit_cost) AS lost_margin
  FROM v_lost_sales AS v
  JOIN products AS p USING (product_id)
  GROUP BY v.product_id
),
buffer AS (
  SELECT l.product_id, sum(l.requested_qty) * 14 * p.unit_cost * 0.20 / 365 AS holding
  FROM order_lines AS l
  JOIN products AS p USING (product_id)
  GROUP BY l.product_id, p.unit_cost
)
SELECT count(*) AS products,
       count(*) FILTER (WHERE lost.lost_margin > buffer.holding) AS worth_a_buffer,
       round(sum(lost.lost_margin)) AS lost_margin,
       round(sum(buffer.holding)) AS buffer_cost
FROM lost
JOIN buffer USING (product_id);

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_stockouts, v_lost_sales, stock_balance, v_reorder_alerts;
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

CREATE VIEW v_lost_sales AS
SELECT l.order_id, l.line_no, l.product_id, o.warehouse_id, l.requested_date AS day,
       l.requested_qty - l.fulfilled_qty AS lost_units,
       (l.requested_qty - l.fulfilled_qty) * l.unit_price AS lost_value
FROM order_lines AS l
JOIN sales_orders AS o USING (order_id)
WHERE l.fulfilled_qty < l.requested_qty;

CREATE VIEW v_stockouts AS
WITH net AS (
  SELECT product_id, warehouse_id, move_ts::date AS day, sum(qty) AS moved
  FROM clean_stock_moves
  GROUP BY product_id, warehouse_id, move_ts::date
),
cal AS (
  SELECT n.product_id, n.warehouse_id, g.d::date AS day
  FROM (SELECT product_id, warehouse_id, min(day) AS first_day
        FROM net
        GROUP BY product_id, warehouse_id) AS n
  CROSS JOIN generate_series(date '2025-01-01', date '2026-06-30', interval '1 day') AS g(d)
  WHERE g.d::date >= n.first_day
),
daily AS (
  SELECT c.product_id, c.warehouse_id, c.day,
         sum(coalesce(n.moved, 0)) OVER (PARTITION BY c.product_id, c.warehouse_id ORDER BY c.day) AS balance
  FROM cal AS c
  LEFT JOIN net AS n USING (product_id, warehouse_id, day)
),
islands AS (
  SELECT product_id, warehouse_id, min(day) AS first_day, max(day) AS last_day, count(*) AS days
  FROM (SELECT product_id, warehouse_id, day,
               day - (row_number() OVER (PARTITION BY product_id, warehouse_id ORDER BY day))::int AS grp
        FROM daily
        WHERE balance <= 0) AS e
  GROUP BY product_id, warehouse_id, grp
)
SELECT i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days,
       count(v.order_id) AS short_lines,
       coalesce(sum(v.lost_units), 0) AS lost_units,
       coalesce(sum(v.lost_value), 0) AS lost_value,
       i.last_day = date '2026-06-30' AS still_empty
FROM islands AS i
LEFT JOIN v_lost_sales AS v ON v.product_id = i.product_id AND v.warehouse_id = i.warehouse_id
                           AND v.day BETWEEN i.first_day AND i.last_day
GROUP BY i.product_id, i.warehouse_id, i.first_day, i.last_day, i.days;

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

-- LEFT JOIN of po_lines and purchase_orders, A CTE
WITH deliveries AS (
  SELECT l.product_id, po.warehouse_id, l.received_date,
         min(po.order_date) AS order_date, min(po.promised_date) AS promised_date
  FROM po_lines AS l
  JOIN purchase_orders AS po USING (po_id)
  GROUP BY l.product_id, po.warehouse_id, l.received_date
),
c AS (
  SELECT s.lost_value,
         CASE WHEN d.promised_date IS NULL THEN 'no delivery ended it'
              WHEN d.promised_date < s.first_day THEN 'supplier was late'
              WHEN d.order_date > s.first_day THEN 'ordered after it began'
              ELSE 'ordered too late for the promise' END AS cause
  FROM v_stockouts AS s
  LEFT JOIN deliveries AS d ON d.product_id = s.product_id AND d.warehouse_id = s.warehouse_id
                           AND d.received_date = s.last_day + 1
  WHERE s.lost_value > 0
)
SELECT cause, count(*) AS islands, round(sum(lost_value)) AS lost_value,
       round(100 * sum(lost_value) / sum(sum(lost_value)) OVER (), 1) AS share
FROM c
GROUP BY cause
ORDER BY lost_value DESC;

-- Join v_lost_sales and v_reorder_alerts
SELECT a.status, count(DISTINCT v.product_id) AS products, round(sum(v.lost_value)) AS lost_90_days
FROM v_lost_sales AS v
JOIN v_reorder_alerts AS a USING (product_id)
WHERE v.day > date '2026-06-30' - 90
GROUP BY a.status
ORDER BY lost_90_days DESC;
