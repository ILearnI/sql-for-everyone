-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Recommendations and README
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-recommendations-and-readme/

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dash_reader') THEN
    DROP OWNED BY dash_reader;
    DROP ROLE dash_reader;
  END IF;
END $$;
DROP MATERIALIZED VIEW IF EXISTS mv_dash_products;
DROP VIEW IF EXISTS dash_kpis, dash_products, dash_warehouses, dash_suppliers, dash_monthly, dash_exceptions;
DROP VIEW IF EXISTS v_transfer_plan, v_wh_cover, v_transfers, v_stockouts, v_lost_sales, stock_balance, stock_cover,
                    v_reorder_alerts, v_abc, v_supplier_scorecard;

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

CREATE VIEW v_abc AS
WITH rev AS (
  SELECT p.product_id, p.name, p.category, sum(l.fulfilled_qty * l.unit_price) AS revenue
  FROM order_lines AS l
  JOIN products AS p USING (product_id)
  GROUP BY p.product_id, p.name, p.category
), cum AS (
  SELECT *, row_number() OVER (ORDER BY revenue DESC, product_id) AS rnk,
         sum(revenue) OVER (ORDER BY revenue DESC, product_id) / sum(revenue) OVER () AS cum_share
  FROM rev
)
SELECT product_id, name, category, revenue, rnk,
       round(100 * cum_share, 1) AS cum_pct,
       CASE WHEN cum_share <= 0.80 THEN 'A'
            WHEN cum_share <= 0.95 THEN 'B'
            ELSE 'C' END AS abc_class
FROM cum;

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

CREATE VIEW dash_kpis AS
SELECT date '2026-06-30' AS as_of,
       (SELECT sum(on_hand) FROM stock_on_hand) AS network_units,
       (SELECT round(sum(s.on_hand * p.unit_cost))
        FROM stock_on_hand AS s JOIN products AS p USING (product_id)) AS stock_value,
       (SELECT round(sum(fulfilled_qty * unit_price)) FROM order_lines) AS revenue,
       (SELECT round(100.0 * sum(fulfilled_qty * unit_price) / sum(requested_qty * unit_price), 1)
        FROM order_lines) AS fill_pct,
       (SELECT round(sum(lost_value)) FROM v_lost_sales) AS lost_value,
       (SELECT count(*) FROM v_reorder_alerts WHERE status <> 'ok') AS at_reorder,
       (SELECT count(*) FROM v_reorder_alerts WHERE status = 'order now') AS order_now,
       (SELECT count(*) FROM v_reorder_alerts WHERE status = 'expedite') AS expedite,
       (SELECT round(100.0 * avg((l.received_date > p.promised_date)::int), 1)
        FROM po_lines AS l JOIN purchase_orders AS p USING (po_id)
        WHERE l.received_date IS NOT NULL) AS late_pct,
       (SELECT count(*) FROM v_abc WHERE abc_class = 'A') AS a_products,
       (SELECT sum(sent_qty) FROM v_transfers WHERE received_ts IS NULL) AS in_transit_units,
       (SELECT count(*) FILTER (WHERE result = 'pass') FROM ledger_checks) AS checks_passed,
       (SELECT count(*) FROM ledger_checks) AS checks_total;

CREATE VIEW dash_products AS
SELECT a.product_id, a.name, b.category, a.supplier, b.abc_class,
       round(b.revenue) AS revenue, a.on_hand, a.on_order, a.days_cover, a.margin_days, a.status,
       coalesce(l.lost_value, 0) AS lost_value,
       coalesce(s.empty_days, 0) AS empty_days
FROM v_reorder_alerts AS a
JOIN v_abc AS b USING (product_id)
LEFT JOIN (SELECT product_id, sum(lost_value) AS lost_value
           FROM v_lost_sales
           GROUP BY product_id) AS l USING (product_id)
LEFT JOIN (SELECT product_id, sum(days) AS empty_days
           FROM v_stockouts
           GROUP BY product_id) AS s USING (product_id);

CREATE VIEW dash_warehouses AS
WITH c AS (
  SELECT warehouse_id, sum(on_hand) AS on_hand,
         round(sum(on_hand) / nullif(sum(daily), 0)) AS days_cover,
         count(*) FILTER (WHERE days_cover < 20) AS short_pairs,
         count(*) FILTER (WHERE days_cover > 120) AS heavy_pairs
  FROM v_wh_cover
  GROUP BY warehouse_id
),
f AS (
  SELECT o.warehouse_id,
         round(100.0 * sum(l.fulfilled_qty * l.unit_price) / sum(l.requested_qty * l.unit_price), 1) AS fill_pct,
         round(sum((l.requested_qty - l.fulfilled_qty) * l.unit_price)) AS lost_value
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  GROUP BY o.warehouse_id
),
sh AS (
  SELECT warehouse_id,
         round(100.0 * sum(-qty) FILTER (WHERE reference LIKE 'COUNT%' AND qty < 0)
               / sum(-qty) FILTER (WHERE move_type = 'shipment'), 2) AS shrink_pct
  FROM clean_stock_moves
  GROUP BY warehouse_id
)
SELECT w.warehouse_id, w.name, w.capacity_units, c.on_hand,
       round(100.0 * c.on_hand / w.capacity_units) AS capacity_pct,
       c.days_cover, c.short_pairs, c.heavy_pairs, f.fill_pct, f.lost_value, sh.shrink_pct
FROM warehouses AS w
JOIN c USING (warehouse_id)
JOIN f USING (warehouse_id)
JOIN sh USING (warehouse_id);

CREATE VIEW dash_suppliers AS
SELECT sc.supplier_id, sc.name, sc.tier, sc.lines, sc.late_pct, sc.avg_days_late, sc.short_pct,
       count(a.product_id) AS products,
       count(a.product_id) FILTER (WHERE a.status IN ('order now', 'expedite')) AS at_risk
FROM v_supplier_scorecard AS sc
JOIN products AS p USING (supplier_id)
JOIN v_reorder_alerts AS a USING (product_id)
GROUP BY sc.supplier_id, sc.name, sc.tier, sc.lines, sc.late_pct, sc.avg_days_late, sc.short_pct;

CREATE VIEW dash_monthly AS
WITH m AS (
  SELECT date_trunc('month', requested_date)::date AS month,
         sum(requested_qty) AS requested_units,
         sum(fulfilled_qty) AS shipped_units,
         round(100.0 * sum(fulfilled_qty * unit_price) / sum(requested_qty * unit_price), 1) AS fill_pct,
         round(sum((requested_qty - fulfilled_qty) * unit_price)) AS lost_value
  FROM order_lines
  GROUP BY 1
),
r AS (
  SELECT date_trunc('month', move_ts)::date AS month, sum(qty) AS received_units
  FROM clean_stock_moves
  WHERE move_type = 'receipt'
  GROUP BY 1
)
SELECT m.month, m.requested_units, m.shipped_units, m.fill_pct, m.lost_value,
       coalesce(r.received_units, 0) AS received_units
FROM m
LEFT JOIN r USING (month);

CREATE VIEW dash_exceptions AS
SELECT 'order now' AS kind, product_id::text AS ref, name AS detail, 1 AS severity
FROM v_reorder_alerts
WHERE status = 'order now'
UNION ALL
SELECT 'expedite', product_id::text, name, 2
FROM v_reorder_alerts
WHERE status = 'expedite'
UNION ALL
SELECT 'missing receipt', 'PO-' || po_id, 'product ' || product_id || ', ' || received_qty || ' units', 3
FROM missing_receipts
UNION ALL
SELECT 'overdue order', 'PO-' || po_id, 'promised ' || promised_date, 3
FROM purchase_orders
WHERE status = 'open' AND promised_date < date '2026-06-30' - 45
UNION ALL
SELECT 'dead stock', p.product_id::text, p.name, 4
FROM products AS p
JOIN stock_on_hand AS s USING (product_id)
GROUP BY p.product_id, p.name
HAVING max(s.last_move) < date '2026-06-30' - 180 AND sum(s.on_hand) > 0;

CREATE MATERIALIZED VIEW mv_dash_products AS
SELECT * FROM dash_products;

CREATE UNIQUE INDEX mv_dash_products_pk ON mv_dash_products (product_id);

COMMENT ON VIEW dash_kpis IS 'One row of headline numbers for the tiles, as of 2026-06-30';
COMMENT ON VIEW dash_products IS 'One row per product: stock, cover, ABC class, alert, lost sales';
COMMENT ON VIEW dash_warehouses IS 'One row per warehouse: stock, cover, fill rate, shrinkage';
COMMENT ON VIEW dash_suppliers IS 'One row per supplier: late rate, short deliveries, products at risk';
COMMENT ON VIEW dash_monthly IS 'One row per month: fill rate, lost sales, units shipped and received';
COMMENT ON VIEW dash_exceptions IS 'Things to act on today: alerts, ledger gaps, overdue orders, dead stock';
COMMENT ON MATERIALIZED VIEW mv_dash_products IS 'Stored copy of dash_products: refresh after each nightly load';
COMMENT ON COLUMN dash_kpis.fill_pct IS 'Shipped value as a percent of requested value';

CREATE ROLE dash_reader NOLOGIN;
GRANT SELECT ON dash_kpis, dash_products, dash_warehouses, dash_suppliers, dash_monthly, dash_exceptions,
                mv_dash_products TO dash_reader;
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

-- Join dash_exceptions and dash_warehouses and v_lost_sales, UNION ALL of two queries
SELECT 1 AS rec, 'products to order or rush' AS finding, count(*)::numeric AS value
FROM dash_exceptions
WHERE kind IN ('order now', 'expedite')
UNION ALL
SELECT 2, 'pairs under 20 days of cover', sum(short_pairs)
FROM dash_warehouses
UNION ALL
SELECT 3, 'lost sales on products marked ok, %', round(100.0 * sum(l.lost_value) FILTER (WHERE p.status = 'ok') / sum(l.lost_value), 1)
FROM v_lost_sales AS l
JOIN dash_products AS p USING (product_id)
WHERE l.day > date '2026-06-30' - 90
UNION ALL
SELECT 4, 'worst supplier late rate, %', max(late_pct)
FROM dash_suppliers
UNION ALL
SELECT 5, 'Westbrook shrinkage, %', shrink_pct
FROM dash_warehouses
WHERE name LIKE 'Westbrook%'
UNION ALL
SELECT 6, 'dead stock products', count(*)
FROM dash_exceptions
WHERE kind = 'dead stock';

-- Join v_lost_sales and v_reorder_alerts
SELECT count(*) AS products, sum(suggested_qty) AS units, round(sum(suggested_qty * unit_cost)) AS po_cost,
       (SELECT round(sum(l.lost_value))
        FROM v_lost_sales AS l
        JOIN v_reorder_alerts AS a USING (product_id)
        WHERE a.status IN ('order now', 'expedite')
          AND l.day > date '2026-06-30' - 90) AS lost_90
FROM v_reorder_alerts
WHERE status IN ('order now', 'expedite');

-- LEFT JOIN of v_transfer_plan and products
SELECT count(*) AS moves, sum(t.qty) AS units, round(sum(t.qty * p.unit_cost)) AS stock_value,
       round(sum(t.qty) * 0.40) AS freight, round(sum(l.lost)) AS lost_90
FROM v_transfer_plan AS t
JOIN products AS p USING (product_id)
LEFT JOIN (SELECT product_id, warehouse_id, sum(lost_value) AS lost
           FROM v_lost_sales
           WHERE day > date '2026-06-30' - 90
           GROUP BY product_id, warehouse_id) AS l
  ON l.product_id = t.product_id AND l.warehouse_id = t.to_wh;

-- LEFT JOIN of v_lost_sales and v_wh_cover, A query with NOT EXISTS
WITH lost AS (
  SELECT product_id, warehouse_id, sum(lost_value) AS lost
  FROM v_lost_sales
  WHERE day > date '2026-06-30' - 90
  GROUP BY product_id, warehouse_id
)
SELECT count(*) AS pairs, sum(need) AS units, round(sum(need * unit_cost)) AS stock_cost, round(sum(lost)) AS lost_90
FROM (SELECT c.product_id, c.warehouse_id, p.unit_cost, l.lost,
             greatest(0, ceil(c.daily * 30) - c.on_hand) AS need
      FROM v_wh_cover AS c
      JOIN products AS p USING (product_id)
      LEFT JOIN lost AS l USING (product_id, warehouse_id)
      WHERE c.days_cover < 20
        AND NOT EXISTS (SELECT 1 FROM v_transfer_plan AS t
                        WHERE t.product_id = c.product_id AND t.to_wh = c.warehouse_id)) AS x;

-- LEFT JOIN of v_lost_sales and v_supplier_scorecard, A CTE
WITH lost AS (
  SELECT product_id, sum(lost_value) AS lost
  FROM v_lost_sales
  WHERE day > date '2026-06-30' - 90
  GROUP BY product_id
)
SELECT sc.name, sc.late_pct, sc.p90_days, count(*) AS products,
       round(sum(a.daily * a.unit_cost) * sc.p90_days) AS buffer_cost, round(sum(l.lost)) AS lost_90
FROM v_supplier_scorecard AS sc
JOIN products AS p USING (supplier_id)
JOIN v_reorder_alerts AS a USING (product_id)
LEFT JOIN lost AS l USING (product_id)
WHERE sc.supplier_id IN (6, 10)
GROUP BY sc.name, sc.late_pct, sc.p90_days
ORDER BY sc.late_pct DESC;

-- Join clean_stock_moves and products
SELECT CASE WHEN m.warehouse_id = 4 THEN 'Westbrook' ELSE 'other five' END AS site,
       sum(-m.qty) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0) AS shrunk_units,
       round(sum(-m.qty * p.unit_cost) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0)) AS shrunk_cost,
       sum(-m.qty) FILTER (WHERE m.move_type = 'shipment') AS shipped_units,
       round(sum(-m.qty * p.unit_cost) FILTER (WHERE m.reference LIKE 'COUNT%' AND m.qty < 0)
             / sum(-m.qty) FILTER (WHERE m.move_type = 'shipment'), 3) AS cost_per_unit
FROM clean_stock_moves AS m
JOIN products AS p USING (product_id)
GROUP BY 1
ORDER BY 1 DESC;

-- Join products and stock_on_hand
SELECT count(*) AS products, sum(units) AS units, round(sum(units * unit_cost)) AS stock_cost,
       round(sum(units * unit_cost) * 0.25) AS holding_per_year
FROM (SELECT p.product_id, p.unit_cost, sum(s.on_hand) AS units
      FROM products AS p
      JOIN stock_on_hand AS s USING (product_id)
      GROUP BY p.product_id, p.unit_cost
      HAVING max(s.last_move) < date '2026-06-30' - 180 AND sum(s.on_hand) > 0) AS d;

-- Query dash_kpis
SELECT as_of, checks_passed, checks_total
FROM dash_kpis;

-- Join pg_class and pg_namespace
SELECT CASE c.relkind WHEN 'r' THEN 'tables' WHEN 'v' THEN 'views' ELSE 'materialized views' END AS kind,
       count(*) AS objects
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'v', 'm')
GROUP BY c.relkind
ORDER BY c.relkind DESC;
