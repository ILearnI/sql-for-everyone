-- SQL for Everyone: From Zero to Confident
-- Portfolio Capstone: Supply Chain and Inventory
-- Lesson: Supply: Brief and the Data
-- Database: supplychain (setup: 00_setup/supplychain-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/supply-brief-and-the-data/

-- UNION ALL of two queries
SELECT 'warehouses' AS table_name, count(*) AS row_count FROM warehouses
UNION ALL SELECT 'suppliers', count(*) FROM suppliers
UNION ALL SELECT 'products', count(*) FROM products
UNION ALL SELECT 'purchase_orders', count(*) FROM purchase_orders
UNION ALL SELECT 'po_lines', count(*) FROM po_lines
UNION ALL SELECT 'sales_orders', count(*) FROM sales_orders
UNION ALL SELECT 'order_lines', count(*) FROM order_lines
UNION ALL SELECT 'stock_moves', count(*) FROM stock_moves;

-- Query warehouses
SELECT warehouse_id, name, city, capacity_units
FROM warehouses
ORDER BY warehouse_id;

-- Join products and suppliers
SELECT p.product_id, p.name, p.category, p.unit_price, s.name AS supplier, s.lead_time_days
FROM products AS p
JOIN suppliers AS s USING (supplier_id)
ORDER BY p.product_id
LIMIT 4;

-- Query stock_moves
SELECT move_id, move_ts::date AS day, move_type, qty, reference
FROM stock_moves
WHERE product_id = 150 AND warehouse_id = 1
ORDER BY move_ts, move_id
LIMIT 5;
