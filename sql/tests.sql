SET search_path TO farm, public;

BEGIN;

-- 1. check_planting_area
-- Корректно
INSERT INTO plantings (field_id, crop_id, employee_id, sow_date, area_ha)
VALUES (1, 1, 2, '2026-04-01', 10)
RETURNING planting_id, field_id, area_ha, status;
-- Ошибка
DO $$ BEGIN
    INSERT INTO plantings (field_id, crop_id, employee_id, sow_date, area_ha)
    VALUES (1, 1, 2, '2026-04-01', 100);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 1: %', SQLERRM;
END $$;

-- 2. check_harvest_date и add_stock
SELECT quantity AS stock_before FROM stock WHERE warehouse_id = 1 AND product_id = 1;
-- Корректно
INSERT INTO harvests (planting_id, product_id, warehouse_id, harvest_date, quantity)
VALUES ((SELECT MAX(planting_id) FROM plantings), 1, 1, '2026-08-15', 40);
SELECT quantity AS stock_after FROM stock WHERE warehouse_id = 1 AND product_id = 1;
SELECT planting_id, status FROM plantings ORDER BY planting_id DESC LIMIT 1;
-- Ошибка
DO $$ BEGIN
    INSERT INTO harvests (planting_id, product_id, warehouse_id, harvest_date, quantity)
    VALUES ((SELECT MAX(planting_id) FROM plantings), 1, 1, '2026-03-01', 40);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 2: %', SQLERRM;
END $$;

-- 3. prepare_order_item
INSERT INTO orders (customer_id, employee_id) VALUES (41, 8);
SELECT quantity AS honey_before FROM stock WHERE warehouse_id = 4 AND product_id = 11;
-- Корректно
INSERT INTO order_items (order_id, product_id, quantity)
VALUES ((SELECT MAX(order_id) FROM orders), 11, 10)
RETURNING order_id, product_id, quantity, unit_price;
SELECT quantity AS honey_after FROM stock WHERE warehouse_id = 4 AND product_id = 11;
-- Ошибка
DO $$ BEGIN
    INSERT INTO order_items (order_id, product_id, quantity)
    VALUES ((SELECT MAX(order_id) FROM orders), 12, 100000);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 3: %', SQLERRM;
END $$;

-- 4. check_payment
-- Корректно
INSERT INTO payments (order_id, method_id, amount)
VALUES ((SELECT MAX(order_id) FROM orders), 1, 6500)
RETURNING order_id, amount;
-- Ошибка
DO $$ BEGIN
    INSERT INTO payments (order_id, method_id, amount)
    VALUES ((SELECT MAX(order_id) FROM orders), 1, 1);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 4: %', SQLERRM;
END $$;

-- 5. cancel_order и protect_order
-- Корректно
UPDATE orders SET status = 'cancelled'
WHERE order_id = (SELECT MAX(order_id) FROM orders)
RETURNING order_id, status;
SELECT quantity AS honey_returned FROM stock WHERE warehouse_id = 4 AND product_id = 11;
SELECT table_name, record_id, old_data, new_data FROM audit_log ORDER BY log_id DESC LIMIT 1;
-- Ошибка
DO $$ BEGIN
    UPDATE orders SET status = 'new' WHERE order_id = 1;
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 5: %', SQLERRM;
END $$;

-- 6. audit_price
-- Корректно
UPDATE products SET price = 700 WHERE product_id = 11;
SELECT table_name, record_id, old_data, new_data FROM audit_log ORDER BY log_id DESC LIMIT 1;
-- Ошибка
DO $$ BEGIN
    UPDATE products SET price = -1 WHERE product_id = 11;
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Тест 6: %', SQLERRM;
END $$;
SELECT COUNT(*) AS price_log_rows FROM audit_log WHERE table_name = 'products' AND record_id = 11;

ROLLBACK;
