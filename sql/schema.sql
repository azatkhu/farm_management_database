DROP SCHEMA IF EXISTS farm CASCADE;
CREATE SCHEMA farm;

SET search_path TO farm, public;

-- 0. Очистка
DROP TABLE IF EXISTS audit_log       CASCADE;
DROP TABLE IF EXISTS payments        CASCADE;
DROP TABLE IF EXISTS payment_methods CASCADE;
DROP TABLE IF EXISTS order_items     CASCADE;
DROP TABLE IF EXISTS orders          CASCADE;
DROP TABLE IF EXISTS customers       CASCADE;
DROP TABLE IF EXISTS stock           CASCADE;
DROP TABLE IF EXISTS harvests        CASCADE;
DROP TABLE IF EXISTS products        CASCADE;
DROP TABLE IF EXISTS plantings       CASCADE;
DROP TABLE IF EXISTS fields          CASCADE;
DROP TABLE IF EXISTS employees       CASCADE;
DROP TABLE IF EXISTS warehouses      CASCADE;
DROP TABLE IF EXISTS units           CASCADE;
DROP TABLE IF EXISTS crops           CASCADE;
DROP TABLE IF EXISTS soil_types      CASCADE;
DROP TABLE IF EXISTS positions       CASCADE;

-- Должности сотрудников
CREATE TABLE positions (
    position_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(50)  					 	 NOT NULL UNIQUE
);

-- Типы почвы
CREATE TABLE soil_types (
    soil_type_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name         VARCHAR(50) 					  	  NOT NULL UNIQUE
);

-- Выращиваемые культуры
CREATE TABLE crops (
    crop_id      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name         VARCHAR(50) 					  	  NOT NULL UNIQUE,
    growing_days INTEGER     					  	  NOT NULL CHECK (growing_days > 0)
);

-- Единицы измерения продукции
CREATE TABLE units (
    unit_id    INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       VARCHAR(30) 							NOT NULL UNIQUE,
    short_name VARCHAR(10) 							NOT NULL UNIQUE
);

-- Способы оплаты
CREATE TABLE payment_methods (
    method_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name      VARCHAR(30) 					   	   NOT NULL UNIQUE
);

-- Склады
CREATE TABLE warehouses (
    warehouse_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name         VARCHAR(50)   					  	  NOT NULL UNIQUE,
    address      VARCHAR(150)  					 	  NOT NULL,
    capacity     NUMERIC(12,3) 					 	  NOT NULL CHECK (capacity > 0)
);

-- Сотрудники
CREATE TABLE employees (
    employee_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   VARCHAR(100) 					 	 NOT NULL,
    phone       VARCHAR(20)  					 	 NOT NULL UNIQUE CHECK (LENGTH(phone) >= 11),
    email       VARCHAR(100) 					 	 NOT NULL UNIQUE CHECK (email LIKE '%@%'),
    hire_date   DATE         					 	 NOT NULL,
    position_id INTEGER     				 	 	 NOT NULL
        REFERENCES positions (position_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Поля (земельные участки)
CREATE TABLE fields (
    field_id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name             VARCHAR(50)  					  	  NOT NULL,
    area_ha          NUMERIC(8,2) 					  	  NOT NULL CHECK (area_ha > 0),
    cadastral_number VARCHAR(30)  					  	  NOT NULL UNIQUE,
    soil_type_id     INTEGER      					  	  NOT NULL
        REFERENCES soil_types (soil_type_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Посевы
CREATE TABLE plantings (
    planting_id       INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    field_id          INTEGER      					   	   NOT NULL
        REFERENCES fields (field_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    crop_id           INTEGER      					   	   NOT NULL
        REFERENCES crops (crop_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    employee_id       INTEGER      					  	   NOT NULL
        REFERENCES employees (employee_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    sow_date          DATE         					   	   NOT NULL,
    plan_harvest_date DATE,                                        
    area_ha           NUMERIC(8,2) 					   	   NOT NULL CHECK (area_ha > 0),
    status            VARCHAR(10)  					   	   NOT NULL DEFAULT 'planned'
        CHECK (status IN ('planned', 'sown', 'harvested')),
    CHECK (plan_harvest_date IS NULL OR plan_harvest_date >= sow_date)
);

-- Продукция
CREATE TABLE products (
    product_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       VARCHAR(80)   						NOT NULL UNIQUE,
    price      NUMERIC(12,2) 						NOT NULL CHECK (price >= 0),
    unit_id    INTEGER       						NOT NULL
        REFERENCES units (unit_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    crop_id    INTEGER   
        REFERENCES crops (crop_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- Сбор урожая
CREATE TABLE harvests (
    harvest_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    planting_id  INTEGER       					  	  NOT NULL
        REFERENCES plantings (planting_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    product_id   INTEGER       					  	  NOT NULL
        REFERENCES products (product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    warehouse_id INTEGER       					  	  NOT NULL
        REFERENCES warehouses (warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    harvest_date DATE          					  	  NOT NULL,
    quantity     NUMERIC(12,3) 					      NOT NULL CHECK (quantity > 0)
);

-- Остатки продукции на складах (связь M:N склады <-> продукция)
CREATE TABLE stock (
    warehouse_id INTEGER       NOT NULL
        REFERENCES warehouses (warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    product_id   INTEGER       NOT NULL
        REFERENCES products (product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    quantity     NUMERIC(12,3) NOT NULL DEFAULT 0
        CHECK (quantity >= 0),
    PRIMARY KEY (warehouse_id, product_id)
);

-- Клиенты
CREATE TABLE customers (
    customer_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) 					 	 NOT NULL,
    phone       VARCHAR(20) 					 	 NOT NULL UNIQUE CHECK (LENGTH(phone) >= 11),   
    email       VARCHAR(100)					 	 NOT NULL UNIQUE CHECK (email LIKE '%@%'),  
    address     VARCHAR(150) 
);

-- Заказы
CREATE TABLE orders (
    order_id    INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id INTEGER     					 	 NOT NULL
        REFERENCES customers (customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    employee_id INTEGER
        REFERENCES employees (employee_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    order_date  DATE        					 	 NOT NULL DEFAULT CURRENT_DATE,
    status      VARCHAR(10) 					 	 NOT NULL DEFAULT 'new'
        CHECK (status IN ('new', 'paid', 'shipped', 'cancelled'))
);

-- Позиции заказа (связь M:N заказы <-> продукция)
CREATE TABLE order_items (
    order_id   INTEGER       NOT NULL
        REFERENCES orders (order_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    product_id INTEGER       NOT NULL
        REFERENCES products (product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    quantity   NUMERIC(12,3) NOT NULL CHECK (quantity > 0), 
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    PRIMARY KEY (order_id, product_id)
);

-- Платежи
CREATE TABLE payments (
    payment_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id   INTEGER       						NOT NULL
        REFERENCES orders (order_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    method_id  INTEGER       						NOT NULL
        REFERENCES payment_methods (method_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    amount     NUMERIC(12,2) 						NOT NULL CHECK (amount > 0),
    paid_at    TIMESTAMP     						NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE audit_log (
    log_id     INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name VARCHAR(50)  						NOT NULL,
    action     VARCHAR(10)  						NOT NULL
        CHECK (action IN ('INSERT', 'UPDATE', 'DELETE')),
    record_id  INTEGER      						NOT NULL,
    old_data   TEXT,
    new_data   TEXT,
    changed_by VARCHAR(50)  						NOT NULL DEFAULT CURRENT_USER,
    changed_at TIMESTAMP    						NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_employees_position  ON employees   (position_id);
CREATE INDEX idx_fields_soil_type    ON fields      (soil_type_id);
CREATE INDEX idx_plantings_field     ON plantings   (field_id);
CREATE INDEX idx_plantings_crop      ON plantings   (crop_id);
CREATE INDEX idx_plantings_employee  ON plantings   (employee_id);
CREATE INDEX idx_products_unit       ON products    (unit_id);
CREATE INDEX idx_products_crop       ON products    (crop_id);
CREATE INDEX idx_harvests_planting   ON harvests    (planting_id);
CREATE INDEX idx_harvests_product    ON harvests    (product_id);
CREATE INDEX idx_harvests_warehouse  ON harvests    (warehouse_id);
CREATE INDEX idx_stock_product       ON stock       (product_id);
CREATE INDEX idx_orders_customer     ON orders      (customer_id);
CREATE INDEX idx_orders_employee     ON orders      (employee_id);
CREATE INDEX idx_order_items_product ON order_items (product_id);
CREATE INDEX idx_payments_order      ON payments    (order_id);
CREATE INDEX idx_payments_method     ON payments    (method_id);
CREATE INDEX idx_audit_log_table     ON audit_log   (table_name, record_id);
