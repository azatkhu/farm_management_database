SET search_path TO farm, public;

-- 1. Сумма существующего заказа
SELECT calc_order_total(1) AS order_1_total;

-- 2. Отчёт об урожае за 2025 год
SELECT * FROM harvest_report('2025-01-01', '2025-12-31');

-- 3. Создание нового заказа и списание остатка
SELECT create_order(41, 8, 11, 10) AS new_order_id;
SELECT quantity AS honey_stock_after
FROM stock
WHERE warehouse_id = 4 AND product_id = 11;

-- 4. Оплата частями (берётся ID заказа, созданного в тесте 3)
SELECT register_payment((SELECT MAX(order_id) FROM orders), 4, 3000) AS payment_1;
SELECT order_id, status, calc_order_total(order_id) AS total
FROM orders
WHERE order_id = (SELECT MAX(order_id) FROM orders);
SELECT register_payment((SELECT MAX(order_id) FROM orders), 1, 3500) AS payment_2;
SELECT order_id, status
FROM orders
WHERE order_id = (SELECT MAX(order_id) FROM orders);

-- 5. Проверка исключений (RAISE EXCEPTION)
DO $$ BEGIN
    PERFORM create_order(1, 8, 11, 100000);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Ошибка create_order: %', SQLERRM;
END $$;

DO $$ BEGIN
    PERFORM register_payment(1, 1, 100);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Ошибка статуса: %', SQLERRM;
END $$;

DO $$ BEGIN
    PERFORM register_payment(91, 1, 99999999);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Ошибка переплаты: %', SQLERRM;
END $$;

DO $$ BEGIN
    PERFORM harvest_report('2026-01-01', '2025-01-01');
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'Ошибка периода: %', SQLERRM;
END $$;