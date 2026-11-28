\set ON_ERROR_STOP on
\encoding UTF8

CREATE SCHEMA IF NOT EXISTS gold;

CREATE TABLE IF NOT EXISTS gold.dim_customers (
    customer_key SERIAL PRIMARY KEY,
    customer_id INT UNIQUE NOT NULL,
    customer_name VARCHAR(100),
    contact_name VARCHAR(100),
    address VARCHAR(150),
    city VARCHAR(50),
    postal_code VARCHAR(25),
    country VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS gold.dim_products (
    product_key SERIAL PRIMARY KEY,
    product_id INT UNIQUE NOT NULL,
    product_name VARCHAR(100),
    unit VARCHAR(50),
    unit_price NUMERIC(10, 2),
    category_name VARCHAR(50),
    category_description TEXT,
    supplier_name VARCHAR(100),
    supplier_country VARCHAR(50),
    supplier_city VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS gold.dim_employees (
    employee_key SERIAL PRIMARY KEY,
    employee_id INT UNIQUE NOT NULL,
    full_name VARCHAR(100),
    first_name VARCHAR(50),
    last_name VARCHAR(50),
    birth_date DATE
);

CREATE TABLE IF NOT EXISTS gold.dim_shippers (
    shipper_key SERIAL PRIMARY KEY,
    shipper_id INT UNIQUE NOT NULL,
    shipper_name VARCHAR(100),
    phone VARCHAR(30)
);

CREATE TABLE IF NOT EXISTS gold.dim_date (
    date_key INT PRIMARY KEY,
    full_date DATE UNIQUE NOT NULL,
    year INT,
    quarter INT,
    month INT,
    month_name VARCHAR(20),
    day INT,
    day_of_week INT,
    day_name VARCHAR(20),
    is_weekend BOOLEAN
);

CREATE TABLE IF NOT EXISTS gold.fact_sales (
    sales_key SERIAL PRIMARY KEY,
    order_detail_id INT NOT NULL,
    order_id INT NOT NULL,
    customer_key INT REFERENCES gold.dim_customers(customer_key),
    product_key INT REFERENCES gold.dim_products(product_key),
    employee_key INT REFERENCES gold.dim_employees(employee_key),
    shipper_key INT REFERENCES gold.dim_shippers(shipper_key),
    order_date_key INT REFERENCES gold.dim_date(date_key),
    unit_price NUMERIC(10, 2),
    quantity INT,
    total_amount NUMERIC(12, 2)
);

BEGIN;

TRUNCATE TABLE
    gold.fact_sales,
    gold.dim_customers,
    gold.dim_products,
    gold.dim_employees,
    gold.dim_shippers,
    gold.dim_date
RESTART IDENTITY;

INSERT INTO gold.dim_customers (
    customer_id,
    customer_name,
    contact_name,
    address,
    city,
    postal_code,
    country
)
SELECT
    customer_id,
    customer_name,
    contact_name,
    address,
    city,
    postal_code,
    country
FROM silver.stg_customers;

INSERT INTO gold.dim_products (
    product_id,
    product_name,
    unit,
    unit_price,
    category_name,
    category_description,
    supplier_name,
    supplier_country,
    supplier_city
)
SELECT
    p.product_id,
    p.product_name,
    p.unit,
    p.unit_price,
    c.category_name,
    c.description,
    s.supplier_name,
    s.country,
    s.city
FROM silver.stg_products p
LEFT JOIN silver.stg_categories c ON p.category_id = c.category_id
LEFT JOIN silver.stg_suppliers s ON p.supplier_id = s.supplier_id;

INSERT INTO gold.dim_employees (
    employee_id,
    full_name,
    first_name,
    last_name,
    birth_date
)
SELECT
    employee_id,
    full_name,
    first_name,
    last_name,
    birth_date
FROM silver.stg_employees;

INSERT INTO gold.dim_shippers (
    shipper_id,
    shipper_name,
    phone
)
SELECT
    shipper_id,
    shipper_name,
    phone
FROM silver.stg_shippers;

INSERT INTO gold.dim_date (
    date_key,
    full_date,
    year,
    quarter,
    month,
    month_name,
    day,
    day_of_week,
    day_name,
    is_weekend
)
SELECT DISTINCT
    TO_CHAR(order_date, 'YYYYMMDD')::INT AS date_key,
    order_date AS full_date,
    EXTRACT(YEAR FROM order_date)::INT AS year,
    EXTRACT(QUARTER FROM order_date)::INT AS quarter,
    EXTRACT(MONTH FROM order_date)::INT AS month,
    TRIM(TO_CHAR(order_date, 'Month')) AS month_name,
    EXTRACT(DAY FROM order_date)::INT AS day,
    EXTRACT(ISODOW FROM order_date)::INT AS day_of_week,
    TRIM(TO_CHAR(order_date, 'Day')) AS day_name,
    (EXTRACT(ISODOW FROM order_date) IN (6, 7)) AS is_weekend
FROM silver.stg_orders
WHERE order_date IS NOT NULL;

INSERT INTO gold.fact_sales (
    order_detail_id,
    order_id,
    customer_key,
    product_key,
    employee_key,
    shipper_key,
    order_date_key,
    unit_price,
    quantity,
    total_amount
)
SELECT
    od.order_detail_id,
    od.order_id,
    dc.customer_key,
    dp.product_key,
    de.employee_key,
    ds.shipper_key,
    TO_CHAR(o.order_date, 'YYYYMMDD')::INT AS order_date_key,
    dp.unit_price,
    od.quantity,
    ROUND((dp.unit_price * od.quantity)::NUMERIC, 2) AS total_amount
FROM silver.stg_order_details od
JOIN silver.stg_orders o ON od.order_id = o.order_id
LEFT JOIN gold.dim_customers dc ON o.customer_id = dc.customer_id
LEFT JOIN gold.dim_products dp ON od.product_id = dp.product_id
LEFT JOIN gold.dim_employees de ON o.employee_id = de.employee_id
LEFT JOIN gold.dim_shippers ds ON o.shipper_id = ds.shipper_id;

COMMIT;