-- ============================================================
-- Даталогическая схема данных (пункт 1)
-- ============================================================

-- 1.2. Каталог номенклатуры / Дерево категорий
-- Adjacency List: parent_id ссылается на родительскую категорию.
-- Неограниченный уровень вложенности без изменения схемы.
CREATE TABLE categories (
    id    SERIAL PRIMARY KEY,
    name  VARCHAR(255) NOT NULL,
    parent_id INTEGER REFERENCES categories(id) ON DELETE CASCADE
);

CREATE INDEX ix_categories_parent_id ON categories(parent_id);

-- 1.1. Номенклатура (наименование, кол-во, цена)
CREATE TABLE products (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(255)   NOT NULL,
    quantity    INTEGER        NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    price       NUMERIC(12, 2) NOT NULL CHECK (price >= 0),
    category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL
);

CREATE INDEX ix_products_category_id ON products(category_id);

-- 1.3. Клиенты (наименование, адрес)
CREATE TABLE clients (
    id      SERIAL PRIMARY KEY,
    name    VARCHAR(255) NOT NULL,
    address TEXT
);

-- 1.4. Заказы покупателей
CREATE TABLE orders (
    id         SERIAL PRIMARY KEY,
    client_id  INTEGER   NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
    created_at TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_orders_client_id  ON orders(client_id);
CREATE INDEX ix_orders_created_at ON orders(created_at);

-- Позиции заказа (связь многие-ко-многим: заказ <-> товар)
-- price фиксирует цену на момент добавления в заказ
CREATE TABLE order_items (
    id         SERIAL PRIMARY KEY,
    order_id   INTEGER        NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id INTEGER        NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    quantity   INTEGER        NOT NULL CHECK (quantity > 0),
    price      NUMERIC(12, 2) NOT NULL CHECK (price >= 0),
    UNIQUE (order_id, product_id)
);

CREATE INDEX ix_order_items_order_id   ON order_items(order_id);
CREATE INDEX ix_order_items_product_id ON order_items(product_id);

-- ============================================================
-- VIEW для пункта 2.3.1
-- «Топ-5 самых покупаемых товаров за последний месяц»
-- ============================================================
CREATE OR REPLACE VIEW top_5_products_last_month AS
WITH RECURSIVE category_tree AS (
    -- Корневые категории (1-й уровень)
    SELECT id, id AS root_id, name AS root_name
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    -- Дочерние категории наследуют корень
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
