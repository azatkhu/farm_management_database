# База данных "Фермерское хозяйство"

Система предназначена для учёта земельных участков, посевов, сборов урожая, складских остатков, продаж клиентам, платежей и аудита изменений.

## Структура репозитория

```text
├── README.md                   Описание проекта и инструкция запуска
├── docs/                       Отчёт (PDF) и диаграммы (концептуальная и ER-модель)
└── sql/
    ├── schema.sql              Создание схемы farm, таблиц, ограничений и индексов (17 таблиц)
    ├── data.sql                Наполнение тестовыми данными (739 строк)
    ├── functions.sql           Пользовательские функции (4 шт.)
    ├── triggers.sql            Триггеры бизнес-логики и аудита (8 шт.)
    ├── queries.sql             Аналитические и отчётные запросы (21 запрос)
    ├── tests.sql               Тесты триггеров (BEGIN ... ROLLBACK)
    └── functions_tests.sql     Демонстрация и проверки пользовательских функций
```

---

## Основные сущности (17 таблиц):

    1) Справочники (5): positions, soil_types, crops, units, payment_methods.

    2) Производство и склад: fields, plantings, harvests, warehouses, products, stock.

    3) Продажи и персонал: employees, customers, orders, order_items, payments.

    4) Аудит: audit_log.

---

## Запуск через pgAdmin

Создайте базу farm

Откройте Query Tool для базы farm и выполните файлы по очереди в том же порядке: schema.sql -> data.sql -> functions.sql 
-> triggers.sql -> queries.sql -> tests.sql -> functions_tests.sql.

---

## Запуск через psql

Создайте базу farm

Выполните скрипты по порядку: 

```bash
psql -d farm -f sql/schema.sql
psql -d farm -f sql/data.sql
psql -d farm -f sql/functions.sql
psql -d farm -f sql/triggers.sql
psql -d farm -f sql/queries.sql
psql -d farm -f sql/tests.sql
psql -d farm -f sql/functions_tests.sql
```
