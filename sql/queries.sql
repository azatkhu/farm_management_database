SET search_path TO farm, public;

-- Простая выборка (WHERE, ORDER BY, LIMIT). Какие самые крупные поля (больше 50 га)?
SELECT field_id, name, area_ha, cadastral_number
FROM fields
WHERE area_ha > 50
ORDER BY area_ha DESC, name
LIMIT 10;

-- INNER JOIN 4-х таблиц. Какие посевы уже убраны, на каком поле, какая культура, кто агроном?
SELECT p.planting_id,
       f.name AS field,
       c.name AS crop,
       e.full_name AS agronomist,
       p.sow_date,
       p.area_ha
FROM plantings p
JOIN fields f ON f.field_id = p.field_id
JOIN crops c ON c.crop_id = p.crop_id
JOIN employees e ON e.employee_id = p.employee_id
WHERE p.status = 'harvested'
ORDER BY p.sow_date, p.planting_id
LIMIT 15;

-- INNER JOIN 5 таблиц. Какие самые крупные позиции в оплаченных заказах?
SELECT o.order_id,
       o.order_date,
       cu.name AS customer,
       pr.name AS product,
       oi.quantity,
       u.short_name AS unit,
       oi.unit_price,
       oi.quantity * oi.unit_price AS line_total
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products pr ON pr.product_id = oi.product_id
JOIN units u ON u.unit_id = pr.unit_id
WHERE o.status = 'paid'
ORDER BY line_total DESC, o.order_id
LIMIT 15;

-- LEFT JOIN поиск записей без связанных данных. Какие поля ни разу не засевались?
SELECT f.field_id, f.name, f.area_ha, s.name AS soil
FROM fields f
JOIN soil_types s ON s.soil_type_id = f.soil_type_id
LEFT JOIN plantings p ON p.field_id = f.field_id
WHERE p.planting_id IS NULL
ORDER BY f.field_id;

-- LEFT JOIN: поиск записей без связанных данных. Какие клиенты зарегистрированы, но ничего не заказывали?
SELECT c.customer_id, c.name, c.email, c.address
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id;

-- LEFT JOIN + GROUP BY (пустая группа остаётся в результате). Сколько видов продукции хранится на каждом складе?
SELECT w.warehouse_id,
       w.name,
       w.capacity,
       COUNT(s.product_id) AS product_positions
FROM warehouses w
LEFT JOIN stock s ON s.warehouse_id = w.warehouse_id
GROUP BY w.warehouse_id, w.name, w.capacity
ORDER BY product_positions DESC, w.warehouse_id;

-- GROUP BY, агрегаты, HAVING. Какие клиенты принесли выручку больше 500 000 (без отменённых заказов)?
SELECT cu.customer_id,
       cu.name,
       COUNT(DISTINCT o.order_id) AS orders_cnt,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS revenue
FROM customers cu
JOIN orders o ON o.customer_id = cu.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status <> 'cancelled'
GROUP BY cu.customer_id, cu.name
HAVING SUM(oi.quantity * oi.unit_price) > 500000
ORDER BY revenue DESC, cu.customer_id;

-- EXPLAIN ANALYZE для запроса сверху:
EXPLAIN ANALYZE
SELECT cu.customer_id, cu.name, SUM(oi.quantity * oi.unit_price)
FROM customers cu
JOIN orders o ON o.customer_id = cu.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status <> 'cancelled'
GROUP BY cu.customer_id, cu.name
HAVING SUM(oi.quantity * oi.unit_price) > 500000;

-- GROUP BY, агрегаты, HAVING.Сколько урожая собрано по культурам (культуры, по которым было не менее 4 поступлений)?
SELECT c.name        AS crop,
       u.short_name  AS unit,
       COUNT(*)      AS deliveries,
       ROUND(SUM(h.quantity), 1) AS total_qty
FROM harvests h
JOIN plantings p ON p.planting_id = h.planting_id
JOIN crops c ON c.crop_id = p.crop_id
JOIN products pr ON pr.product_id = h.product_id
JOIN units u  ON u.unit_id = pr.unit_id
GROUP BY c.name, u.short_name
HAVING COUNT(*) >= 4
ORDER BY total_qty DESC, crop;

-- Скалярный подзапрос, Какие заказы дороже среднего заказа?
SELECT o.order_id,
       cu.name AS customer,
       o.status,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS total
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, cu.name, o.status
HAVING SUM(oi.quantity * oi.unit_price) >
       (SELECT AVG(t.total)
        FROM (SELECT SUM(quantity * unit_price) AS total
              FROM order_items
              GROUP BY order_id) t)
ORDER BY total DESC, o.order_id
LIMIT 10;

-- Подзапрос IN. Какие клиенты покупали мёд?
SELECT customer_id, name, phone
FROM customers
WHERE customer_id IN (SELECT o.customer_id
                      FROM orders o
                      JOIN order_items oi ON oi.order_id = o.order_id
                      JOIN products p ON p.product_id = oi.product_id
                      WHERE p.name LIKE 'Мёд%')
ORDER BY customer_id;

-- Подзапрос EXISTS. Какие агрономы сейчас ведут неубранные посевы (посеяно или запланировано)?
SELECT e.employee_id, e.full_name
FROM employees e
WHERE EXISTS (SELECT 1
              FROM plantings p
              WHERE p.employee_id = e.employee_id
                AND p.status IN ('sown', 'planned'))
ORDER BY e.employee_id;

-- CTE (WITH). Какая урожайность по культурам (единиц продукции с гектара)?
WITH planting_yield AS (
    SELECT p.planting_id,
           p.crop_id,
           p.area_ha,
           u.short_name AS unit,
           SUM(h.quantity) AS qty
    FROM plantings p
    JOIN harvests h ON h.planting_id = p.planting_id
    JOIN products pr ON pr.product_id = h.product_id
    JOIN units u ON u.unit_id = pr.unit_id
    GROUP BY p.planting_id, p.crop_id, p.area_ha, u.short_name
)
SELECT c.name AS crop,
       py.unit,
       COUNT(*)                  AS plantings_cnt,
       ROUND(SUM(py.area_ha), 2) AS area_ha,
       ROUND(SUM(py.qty), 1)     AS qty,
       ROUND(SUM(py.qty) / SUM(py.area_ha), 2) AS yield_per_ha
FROM planting_yield py
JOIN crops c ON c.crop_id = py.crop_id
GROUP BY c.name, py.unit
ORDER BY c.name;

-- Оконная функция SUM() OVER (нарастающий итог и доля) + CTE. Как менялась выручка по месяцам (оплаченные и отгруженные заказы)?
WITH monthly AS (
    SELECT TO_CHAR(o.order_date, 'YYYY-MM') AS month,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY TO_CHAR(o.order_date, 'YYYY-MM')
)
SELECT month,
       ROUND(revenue, 2) AS revenue,
       ROUND(SUM(revenue) OVER (ORDER BY month), 2) AS running_total,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 1) AS share_pct
FROM monthly
ORDER BY month;

-- Оконная функция ROW_NUMBER с PARTITION BY. Какие два самых крупных заказа у каждого менеджера?
WITH order_totals AS (
    SELECT o.order_id, o.employee_id, o.order_date,
           SUM(oi.quantity * oi.unit_price) AS total
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status <> 'cancelled'
    GROUP BY o.order_id, o.employee_id, o.order_date
),
ranked AS (
    SELECT ot.*,
           ROW_NUMBER() OVER (PARTITION BY ot.employee_id ORDER BY ot.total DESC, ot.order_id) AS rn
    FROM order_totals ot
)
SELECT COALESCE(e.full_name, '(без менеджера)') AS manager,
       r.rn,
       r.order_id,
       r.order_date,
       ROUND(r.total, 2) AS total
FROM ranked r
LEFT JOIN employees e ON e.employee_id = r.employee_id
WHERE r.rn <= 2
ORDER BY manager, r.rn;


-- Оконная функция RANK. Рейтинг клиентов по выручке и отставание от лидера
WITH customer_revenue AS (
    SELECT cu.customer_id, cu.name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM customers cu
    JOIN orders o ON o.customer_id = cu.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status <> 'cancelled'
    GROUP BY cu.customer_id, cu.name
)
SELECT RANK() OVER (ORDER BY revenue DESC) AS place,
       customer_id,
       name,
       ROUND(revenue, 2) AS revenue,
       ROUND(MAX(revenue) OVER () - revenue, 2) AS gap_to_leader
FROM customer_revenue
ORDER BY place, customer_id
LIMIT 10;

-- Операции над множествами: UNION. Единый список контактов клиентов и сотрудников
SELECT name, email, 'клиент' AS kind
FROM customers
UNION
SELECT full_name, email, 'сотрудник'
FROM employees
ORDER BY kind, name
LIMIT 20;

-- Операции над множествами: EXCEPT. Какая продукция продаётся, но не собирается с наших полей?
SELECT p.product_id, p.name
FROM products p
WHERE p.product_id IN (SELECT product_id FROM order_items
                       EXCEPT
                       SELECT product_id FROM harvests)
ORDER BY p.product_id;

-- Операции над множествами: INTERSECT. Какие клиенты и отменяли заказы, и успешно покупали (оплачено или отгружено)?
SELECT customer_id, name
FROM customers
WHERE customer_id IN (SELECT customer_id FROM orders WHERE status = 'cancelled'
                      INTERSECT
                      SELECT customer_id FROM orders WHERE status IN ('paid', 'shipped'))
ORDER BY customer_id;

-- CASE, работа с датами и строками. Класс заказа по сумме, домен почты клиента, за сколько дней он заплатил
WITH totals AS (
    SELECT order_id, SUM(quantity * unit_price) AS total
    FROM order_items
    GROUP BY order_id
),
first_pay AS (
    SELECT order_id, MIN(paid_at) AS first_paid
    FROM payments
    GROUP BY order_id
)
SELECT o.order_id,
       o.status,
       cu.name AS customer,
       UPPER(SPLIT_PART(cu.email, '@', 2)) AS email_domain,
       EXTRACT(YEAR FROM o.order_date) AS order_year,
       ROUND(t.total, 2) AS total,
       CASE WHEN t.total >= 200000 THEN 'крупный'
            WHEN t.total >= 50000  THEN 'средний'
            ELSE 'мелкий'
       END AS size_class,
       CAST(fp.first_paid AS DATE) - o.order_date AS days_to_first_payment
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
JOIN totals t ON t.order_id = o.order_id
LEFT JOIN first_pay fp ON fp.order_id = o.order_id
ORDER BY t.total DESC, o.order_id
LIMIT 15;

-- Представление (CREATE VIEW). Сводка по заказам: сумма, оплачено, остаток к оплате. Вопрос после CREATE
DROP VIEW IF EXISTS v_order_summary;

CREATE VIEW v_order_summary AS
SELECT o.order_id,
       o.order_date,
       o.status,
       cu.customer_id,
       cu.name AS customer,
       COALESCE(t.total, 0) AS total,
       COALESCE(p.paid, 0) AS paid,
       COALESCE(t.total, 0) - COALESCE(p.paid, 0) AS balance
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
LEFT JOIN (SELECT order_id, SUM(quantity * unit_price) AS total
           FROM order_items
           GROUP BY order_id) t ON t.order_id = o.order_id
LEFT JOIN (SELECT order_id, SUM(amount) AS paid
           FROM payments
           GROUP BY order_id) p ON p.order_id = o.order_id;

-- Вопрос: какие новые заказы ещё не оплачены полностью?
SELECT order_id, order_date, customer,
       ROUND(total, 2) AS total,
       ROUND(paid, 2) AS paid,
       ROUND(balance, 2) AS balance
FROM v_order_summary
WHERE status = 'new' AND balance > 0
ORDER BY balance DESC, order_id;

-- Запрос к представлению с группировкой. У каких клиентов суммарная задолженность по неотменённым заказам больше 100 000?
SELECT customer_id,
       customer,
       COUNT(*) AS open_orders,
       ROUND(SUM(balance), 2) AS debt
FROM v_order_summary
WHERE status <> 'cancelled' AND balance > 0
GROUP BY customer_id, customer
HAVING SUM(balance) > 100000
ORDER BY debt DESC, customer_id;



