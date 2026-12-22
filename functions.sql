SET search_path TO farm, public;

-- 1. Скалярная функция: сумма заказа
CREATE OR REPLACE FUNCTION calc_order_total(p_order_id INTEGER)
RETURNS NUMERIC
LANGUAGE sql
STABLE
AS $$
    SELECT COALESCE(SUM(quantity * unit_price), 0)::NUMERIC(12,2)
    FROM order_items
    WHERE order_id = p_order_id;
$$;

-- 2. Табличная функция: отчёт об урожае за период
CREATE OR REPLACE FUNCTION harvest_report(p_date_from DATE, p_date_to DATE)
RETURNS TABLE (
    crop_name VARCHAR,
    unit_name VARCHAR,
    plantings_cnt BIGINT,
    area_total NUMERIC,
    qty_total NUMERIC,
    yield_per_ha NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_date_from IS NULL OR p_date_to IS NULL OR p_date_from > p_date_to THEN
        RAISE EXCEPTION 'Некорректный период: с % по %', p_date_from, p_date_to;
    END IF;

    RETURN QUERY
    WITH per_planting AS (
        SELECT p.planting_id, p.crop_id, pr.unit_id, p.area_ha, SUM(h.quantity) AS qty
        FROM harvests h
        JOIN plantings p ON p.planting_id = h.planting_id
        JOIN products pr ON pr.product_id = h.product_id
        WHERE h.harvest_date BETWEEN p_date_from AND p_date_to
        GROUP BY p.planting_id, p.crop_id, pr.unit_id, p.area_ha
    )
    SELECT c.name, u.short_name, COUNT(*), SUM(pp.area_ha), ROUND(SUM(pp.qty), 1),
           ROUND(SUM(pp.qty) / SUM(pp.area_ha), 2)
    FROM per_planting pp
    JOIN crops c ON c.crop_id = pp.crop_id
    JOIN units u ON u.unit_id = pp.unit_id
    GROUP BY c.name, u.short_name
    ORDER BY c.name;
END;
$$;

-- 3. Бизнес-операция: создать заказ с первой позицией
CREATE OR REPLACE FUNCTION create_order(
    p_customer_id INTEGER,
    p_employee_id INTEGER,
    p_product_id INTEGER,
    p_quantity NUMERIC
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id INTEGER;
    v_price NUMERIC(12,2);
    v_stock NUMERIC(12,3);
    v_wh_id INTEGER;
BEGIN
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE EXCEPTION 'Количество должно быть больше 0';
    END IF;

    SELECT price INTO v_price FROM products WHERE product_id = p_product_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Продукция % не найдена', p_product_id;
    END IF;

    SELECT warehouse_id, quantity INTO v_wh_id, v_stock
    FROM stock
    WHERE product_id = p_product_id AND quantity >= p_quantity
    ORDER BY quantity DESC
    LIMIT 1;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Недостаточно остатка продукции % на одном складе', p_product_id;
    END IF;

    INSERT INTO orders (customer_id, employee_id)
    VALUES (p_customer_id, p_employee_id)
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    VALUES (v_order_id, p_product_id, p_quantity, v_price);

    UPDATE stock
    SET quantity = quantity - p_quantity
    WHERE warehouse_id = v_wh_id AND product_id = p_product_id;

    RETURN v_order_id;
END;
$$;

-- 4. Бизнес-операция: принять платёж
CREATE OR REPLACE FUNCTION register_payment(
    p_order_id INTEGER,
    p_method_id INTEGER,
    p_amount NUMERIC
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR(10);
    v_total NUMERIC(12,2);
    v_paid NUMERIC(12,2);
    v_payment_id INTEGER;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Сумма платежа должна быть больше 0';
    END IF;

    SELECT status INTO v_status FROM orders WHERE order_id = p_order_id;
    IF NOT FOUND OR v_status <> 'new' THEN
        RAISE EXCEPTION 'Платёж возможен только для нового заказа %', p_order_id;
    END IF;

    v_total := calc_order_total(p_order_id);
    SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM payments WHERE order_id = p_order_id;

    IF v_paid + p_amount > v_total THEN
        RAISE EXCEPTION 'Переплата по заказу %: остаток %', p_order_id, v_total - v_paid;
    END IF;

    INSERT INTO payments (order_id, method_id, amount)
    VALUES (p_order_id, p_method_id, p_amount)
    RETURNING payment_id INTO v_payment_id;

    IF v_paid + p_amount = v_total THEN
        UPDATE orders SET status = 'paid' WHERE order_id = p_order_id;
    END IF;

    RETURN v_payment_id;
END;
$$;