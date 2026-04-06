-- ============================================================
-- Пункт 2. SQL-запросы
-- ============================================================


-- ============================================================
-- 2.1. Сумма товаров, заказанных каждым клиентом
--      (Наименование клиента, сумма)
-- ============================================================

SELECT
    c.name                                   AS client_name,
    COALESCE(SUM(oi.quantity * oi.price), 0) AS total_sum
FROM clients c
LEFT JOIN orders o      ON o.client_id = c.id
LEFT JOIN order_items oi ON oi.order_id = o.id
GROUP BY c.id, c.name
ORDER BY total_sum DESC;


-- ============================================================
-- 2.2. Количество дочерних элементов первого уровня вложенности
--      для каждой категории номенклатуры
--
-- Ожидаемый результат (по примеру из ТЗ):
--   Бытовая техника      | 3
--     Стиральные машины  | 0
--     Холодильники       | 2
--       однокамерные     | 0
--       двухкамерные     | 0
--     Телевизоры         | 0
--   Компьютеры           | 2
--     Ноутбуки           | 2
--       17"              | 0
--       19"              | 0
--     Моноблоки          | 0
-- ============================================================

SELECT
    c.id,
    c.name,
    COUNT(child.id) AS children_count
FROM categories c
LEFT JOIN categories child ON child.parent_id = c.id
GROUP BY c.id, c.name
ORDER BY c.id;


-- ============================================================
-- 2.3.1. VIEW «Топ-5 самых покупаемых товаров за последний месяц»
--        (по количеству штук в заказах)
--
-- Столбцы: Наименование товара, Категория 1-го уровня,
--          Общее количество проданных штук
-- ============================================================

CREATE OR REPLACE VIEW top_5_products_last_month AS
WITH RECURSIVE category_tree AS (
    -- Базовый случай: корневые категории (1-й уровень)
    SELECT id, id AS root_id, name AS root_name
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    -- Рекурсия: дочерние категории наследуют корень
    SELECT c.id, ct.root_id, ct.root_name
    FROM categories c
    JOIN category_tree ct ON c.parent_id = ct.id
)
SELECT
    p.name                AS product_name,
    ct.root_name          AS category_level_1,
    SUM(oi.quantity)      AS total_sold
FROM order_items oi
JOIN orders o   ON o.id  = oi.order_id
JOIN products p ON p.id  = oi.product_id
LEFT JOIN category_tree ct ON ct.id = p.category_id
WHERE o.created_at >= CURRENT_DATE - INTERVAL '1 month'
GROUP BY p.id, p.name, ct.root_name
ORDER BY total_sold DESC
LIMIT 5;

-- Использование:
SELECT * FROM top_5_products_last_month;


-- ============================================================
-- 2.3.2. Анализ и оптимизация
-- ============================================================

/*
Проблемы текущего запроса при росте данных (тысячи заказов в день):

1. RECURSIVE CTE для категорий выполняется при каждом вызове view,
   обходя всё дерево категорий заново.

2. Фильтрация по orders.created_at при большом объёме таблицы orders
   требует эффективной индексации.

3. JOIN между order_items, orders и products на миллионах строк
   становится дорогим.

--- Варианты оптимизации ---

A) MATERIALIZED VIEW вместо обычного VIEW:
   - Создать MATERIALIZED VIEW и обновлять по расписанию (например, раз в час).
   - Это устраняет повторное вычисление рекурсивного CTE при каждом SELECT.

   CREATE MATERIALIZED VIEW top_5_products_last_month_mat AS
   ...тело запроса...;

   -- Обновление:
   REFRESH MATERIALIZED VIEW CONCURRENTLY top_5_products_last_month_mat;

B) Денормализация: добавить поле root_category_id в таблицу products:
   - ALTER TABLE products ADD COLUMN root_category_id INTEGER REFERENCES categories(id);
   - Заполнять при вставке/обновлении товара (триггер или в логике приложения).
   - Это полностью исключает рекурсивный CTE из запроса.

C) Индексы (уже добавлены в schema.sql):
   - ix_orders_created_at — ускоряет фильтрацию по дате.
   - ix_order_items_order_id — ускоряет JOIN order_items → orders.
   - ix_order_items_product_id — ускоряет JOIN order_items → products.
   - ix_products_category_id — ускоряет JOIN products → categories.

   Дополнительно можно создать составной индекс:
   CREATE INDEX ix_orders_created_at_id ON orders(created_at, id);

D) Партиционирование таблицы orders по дате (created_at):
   - При тысячах заказов в день таблица быстро растёт.
   - Партиционирование по месяцам позволит PostgreSQL сканировать
     только нужную партицию при фильтрации WHERE created_at >= ...

   CREATE TABLE orders (
       ...
   ) PARTITION BY RANGE (created_at);

   CREATE TABLE orders_2025_01 PARTITION OF orders
       FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');

E) Ltree-расширение PostgreSQL для дерева категорий:
   - Вместо рекурсивного CTE можно использовать тип ltree.
   - Путь категории хранится как 'root.child.grandchild'.
   - Поиск корневой категории: subpath(path, 0, 1).
   - Это значительно быстрее рекурсии на глубоких деревьях.
*/
