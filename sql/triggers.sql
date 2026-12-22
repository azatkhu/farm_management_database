SET search_path TO farm, public;

-- 1. Площадь посева не больше площади поля (правило 2)
CREATE OR REPLACE FUNCTION trg_check_planting_area()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_area NUMERIC(8,2);
BEGIN
    SELECT area_ha INTO v_area FROM fields WHERE field_id = NEW.field_id;
    IF NEW.area_ha > v_area THEN
        RAISE EXCEPTION 'Площадь посева % га больше площади поля % га', NEW.area_ha, v_area;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER check_planting_area
BEFORE INSERT OR UPDATE ON plantings
FOR EACH ROW EXECUTE FUNCTION trg_check_planting_area();

-- 2. Дата сбора не раньше даты посева (правило 3)
CREATE OR REPLACE FUNCTION trg_check_harvest_date()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_sow DATE;
BEGIN
    SELECT sow_date INTO v_sow FROM plantings WHERE planting_id = NEW.planting_id;
    IF NEW.harvest_date < v_sow THEN
        RAISE EXCEPTION 'Дата сбора % раньше даты посева %', NEW.harvest_date, v_sow;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER check_harvest_date
BEFORE INSERT ON harvests
FOR EACH ROW EXECUTE FUNCTION trg_check_harvest_date();

-- 3. Сбор урожая увеличивает остаток, посев получает статус «убран» (правило 4)
CREATE OR REPLACE FUNCTION trg_add_stock()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO stock (warehouse_id, product_id, quantity)
    VALUES (NEW.warehouse_id, NEW.product_id, NEW.quantity)
    ON CONFLICT (warehouse_id, product_id)
    DO UPDATE SET quantity = stock.quantity + EXCLUDED.quantity;

    UPDATE plantings SET status = 'harvested' WHERE planting_id = NEW.planting_id;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER add_stock
AFTER INSERT ON harvests
FOR EACH ROW EXECUTE FUNCTION trg_add_stock();

-- 4. Позиция заказа: проверка остатка, цена и списание (правила 6 и 7)
CREATE OR REPLACE FUNCTION trg_prepare_order_item()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR(10);
    v_wh_id INTEGER;
BEGIN
    SELECT status INTO v_status FROM orders WHERE order_id = NEW.order_id;
    IF v_status <> 'new' THEN
        RAISE EXCEPTION 'Добавлять позиции можно только в новый заказ %', NEW.order_id;
    END IF;

    SELECT warehouse_id INTO v_wh_id
    FROM stock
    WHERE product_id = NEW.product_id AND quantity >= NEW.quantity
    ORDER BY quantity DESC
    LIMIT 1;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Недостаточно остатка продукции %', NEW.product_id;
    END IF;

    IF NEW.unit_price IS NULL THEN
        SELECT price INTO NEW.unit_price FROM products WHERE product_id = NEW.product_id;
    END IF;

    UPDATE stock SET quantity = quantity - NEW.quantity
    WHERE warehouse_id = v_wh_id AND product_id = NEW.product_id;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER prepare_order_item
BEFORE INSERT ON order_items
FOR EACH ROW EXECUTE FUNCTION trg_prepare_order_item();

-- 5. Сумма платежей не больше суммы заказа (правило 10)
CREATE OR REPLACE FUNCTION trg_check_payment()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_paid NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM payments WHERE order_id = NEW.order_id;
    IF v_paid + NEW.amount > calc_order_total(NEW.order_id) THEN
        RAISE EXCEPTION 'Переплата по заказу %', NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER check_payment
BEFORE INSERT ON payments
FOR EACH ROW EXECUTE FUNCTION trg_check_payment();

-- 6. Отгруженный и отменённый заказ изменять нельзя (правило 14)
CREATE OR REPLACE FUNCTION trg_protect_order()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.status IN ('shipped', 'cancelled') THEN
        RAISE EXCEPTION 'Заказ % в статусе % изменять нельзя', OLD.order_id, OLD.status;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER protect_order
BEFORE UPDATE ON orders
FOR EACH ROW EXECUTE FUNCTION trg_protect_order();

-- 7. Отмена заказа: возврат товара на склад и запись в журнал (процесс 3), товар возвращается на склад, где этой продукции больше всего
CREATE OR REPLACE FUNCTION trg_cancel_order()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    
    UPDATE stock s
    SET quantity = s.quantity + oi.quantity
    FROM order_items oi
    WHERE oi.order_id = NEW.order_id
      AND s.product_id = oi.product_id
      AND s.warehouse_id = (SELECT warehouse_id FROM stock
                            WHERE product_id = oi.product_id
                            ORDER BY quantity DESC
                            LIMIT 1);

    INSERT INTO audit_log (table_name, action, record_id, old_data, new_data)
    VALUES ('orders', 'UPDATE', NEW.order_id,
            'status=' || OLD.status, 'status=' || NEW.status);
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER cancel_order
AFTER UPDATE OF status ON orders
FOR EACH ROW WHEN (NEW.status = 'cancelled')
EXECUTE FUNCTION trg_cancel_order();

-- 8. Аудит изменения цены продукции (правило 15)
CREATE OR REPLACE FUNCTION trg_audit_price()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO audit_log (table_name, action, record_id, old_data, new_data)
    VALUES ('products', 'UPDATE', NEW.product_id,
            'price=' || OLD.price, 'price=' || NEW.price);
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER audit_price
AFTER UPDATE OF price ON products
FOR EACH ROW WHEN (OLD.price IS DISTINCT FROM NEW.price)
EXECUTE FUNCTION trg_audit_price();
