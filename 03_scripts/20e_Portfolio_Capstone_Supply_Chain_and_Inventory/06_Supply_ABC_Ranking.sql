-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: ABC Ranking
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-abc-ranking/
-- This lesson changes data. To start over: docker compose down -v, then docker compose up -d --wait

-- Window function sum, Join order_lines and products and rev
WITH rev AS (
  SELECT p.product_id, p.name, sum(l.fulfilled_qty * l.unit_price) AS revenue
  FROM order_lines AS l
  JOIN products AS p USING (product_id)
  GROUP BY p.product_id, p.name
)
SELECT product_id, name, round(revenue) AS revenue,
       round(100 * revenue / sum(revenue) OVER (), 2) AS share_pct
FROM rev
ORDER BY revenue DESC
LIMIT 5;

-- Window function row_number, sum, A CTE
WITH rev AS (
  SELECT product_id, sum(fulfilled_qty * unit_price) AS revenue
  FROM order_lines
  GROUP BY product_id
)
SELECT row_number() OVER (ORDER BY revenue DESC, product_id) AS rnk, product_id, round(revenue) AS revenue,
       round(100 * sum(revenue) OVER (ORDER BY revenue DESC, product_id) / sum(revenue) OVER (), 1) AS cum_pct
FROM rev
ORDER BY rnk
LIMIT 6;

-- Window function sum, A CTE
WITH rev AS (
  SELECT product_id, sum(fulfilled_qty * unit_price) AS revenue
  FROM order_lines
  GROUP BY product_id
), cum AS (
  SELECT product_id, revenue,
         sum(revenue) OVER (ORDER BY revenue DESC, product_id) / sum(revenue) OVER () AS cum_share
  FROM rev
)
SELECT CASE WHEN cum_share <= 0.80 THEN 'A'
            WHEN cum_share <= 0.95 THEN 'B'
            ELSE 'C' END AS abc_class,
       count(*) AS products,
       round(sum(revenue)) AS revenue,
       round(100 * sum(revenue) / sum(sum(revenue)) OVER (), 1) AS share_pct
FROM cum
GROUP BY 1
ORDER BY 1;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_abc;

-- Create the view v_abc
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

-- Query v_abc
SELECT rnk, product_id, round(revenue) AS revenue, cum_pct, abc_class
FROM v_abc
WHERE rnk IN (1, 5, 10, 25, 50, 79, 80, 100, 150, 196, 300)
ORDER BY rnk;

-- Setup: in the video this ran off-screen before the next query (it prepares or resets the objects the query needs)
DROP VIEW IF EXISTS v_abc;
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

-- Group v_abc
SELECT category,
       count(*) FILTER (WHERE abc_class = 'A') AS a,
       count(*) FILTER (WHERE abc_class = 'B') AS b,
       count(*) FILTER (WHERE abc_class = 'C') AS c,
       round(100 * sum(revenue) FILTER (WHERE abc_class = 'A') / sum(revenue), 1) AS a_share
FROM v_abc
GROUP BY category
ORDER BY a_share DESC;

-- Window function sum, Join order_lines and sales_orders and w
WITH w AS (
  SELECT o.warehouse_id, l.product_id, sum(l.fulfilled_qty * l.unit_price) AS revenue
  FROM order_lines AS l
  JOIN sales_orders AS o USING (order_id)
  GROUP BY o.warehouse_id, l.product_id
), c AS (
  SELECT warehouse_id, product_id,
         sum(revenue) OVER (PARTITION BY warehouse_id ORDER BY revenue DESC, product_id)
         / sum(revenue) OVER (PARTITION BY warehouse_id) AS cum_share
  FROM w
)
SELECT wh.name,
       count(*) FILTER (WHERE c.cum_share <= 0.80) AS local_a,
       count(*) FILTER (WHERE c.cum_share <= 0.80 AND v.abc_class <> 'A') AS not_a_overall
FROM c
JOIN warehouses AS wh USING (warehouse_id)
JOIN v_abc AS v USING (product_id)
GROUP BY wh.name
ORDER BY not_a_overall DESC;

-- LEFT JOIN of stock_moves and order_lines, A CTE
WITH s AS (
  SELECT product_id, sum(qty) AS units FROM stock_moves GROUP BY product_id
), d AS (
  SELECT product_id, sum(fulfilled_qty) / 90.0 AS daily
  FROM order_lines
  WHERE requested_date > date '2026-06-30' - 90
  GROUP BY product_id
)
SELECT v.abc_class,
       round(sum(s.units * p.unit_cost)) AS stock_value,
       round(100 * sum(s.units * p.unit_cost) / sum(sum(s.units * p.unit_cost)) OVER (), 1) AS value_pct,
       round(sum(s.units) FILTER (WHERE d.daily IS NOT NULL) / sum(d.daily)) AS days_cover
FROM v_abc AS v
JOIN products AS p USING (product_id)
JOIN s USING (product_id)
LEFT JOIN d USING (product_id)
GROUP BY v.abc_class
ORDER BY v.abc_class;

-- Join order_lines and v_abc
SELECT v.abc_class,
       round(100.0 * sum(l.fulfilled_qty) / sum(l.requested_qty), 1) AS fill_pct,
       round(sum((l.requested_qty - l.fulfilled_qty) * l.unit_price)) AS lost_value,
       round(100 * sum((l.requested_qty - l.fulfilled_qty) * l.unit_price)
             / sum(sum((l.requested_qty - l.fulfilled_qty) * l.unit_price)) OVER (), 1) AS lost_share
FROM order_lines AS l
JOIN v_abc AS v USING (product_id)
GROUP BY v.abc_class
ORDER BY v.abc_class;

-- Window function sum, Join requested_date and order_lines and y
WITH y AS (
  SELECT product_id, extract(year FROM requested_date)::int AS yr, sum(fulfilled_qty * unit_price) AS revenue
  FROM order_lines
  GROUP BY 1, 2
), r AS (
  SELECT product_id, yr,
         sum(revenue) OVER (PARTITION BY yr ORDER BY revenue DESC, product_id)
         / sum(revenue) OVER (PARTITION BY yr) AS cum_share
  FROM y
), c AS (
  SELECT product_id, yr,
         CASE WHEN cum_share <= 0.80 THEN 'A' WHEN cum_share <= 0.95 THEN 'B' ELSE 'C' END AS cls
  FROM r
)
SELECT a.cls AS in_2025, b.cls AS in_2026, count(*) AS products
FROM c AS a
JOIN c AS b USING (product_id)
WHERE a.yr = 2025 AND b.yr = 2026
GROUP BY 1, 2
ORDER BY 1, 2;

-- Join order_lines and m and v_abc, A CTE
WITH m AS (
  SELECT product_id, date_trunc('month', requested_date) AS mth, sum(fulfilled_qty) AS units
  FROM order_lines
  GROUP BY 1, 2
), d AS (
  SELECT product_id, stddev_samp(units) / avg(units) AS cv
  FROM m
  GROUP BY product_id
  HAVING count(*) >= 6
)
SELECT v.abc_class,
       count(*) FILTER (WHERE d.cv < 0.4) AS x,
       count(*) FILTER (WHERE d.cv >= 0.4 AND d.cv < 0.7) AS y,
       count(*) FILTER (WHERE d.cv >= 0.7) AS z
FROM v_abc AS v
JOIN d USING (product_id)
GROUP BY v.abc_class
ORDER BY v.abc_class;

-- Window function count, Join stock_moves and order_lines and v_abc
WITH s AS (
  SELECT product_id, sum(qty) AS stock FROM stock_moves GROUP BY product_id
), d AS (
  SELECT product_id, sum(fulfilled_qty) / 90.0 AS daily
  FROM order_lines
  WHERE requested_date > date '2026-06-30' - 90
  GROUP BY product_id
)
SELECT v.rnk, v.name, s.stock, p.reorder_point,
       round(s.stock / d.daily, 1) AS days_cover,
       count(*) OVER () AS a_alerts
FROM v_abc AS v
JOIN products AS p USING (product_id)
JOIN s USING (product_id)
JOIN d USING (product_id)
WHERE v.abc_class = 'A' AND s.stock <= p.reorder_point
ORDER BY days_cover
LIMIT 5;
