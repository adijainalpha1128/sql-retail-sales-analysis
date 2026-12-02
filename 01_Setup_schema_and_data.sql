/* Problem Statement - A retailer has orders, products and customers in separate tables. Management wants to know: how is revenue 
trending month by month, which products and categories earn the most, which customers have never bought, 
and how much does an average order bring in?*/

DROP SCHEMA IF EXISTS retail CASCADE;
CREATE SCHEMA retail;
SET search_path = retail;

CREATE TABLE customers (
    customer_id  INT PRIMARY KEY,
    name         TEXT NOT NULL,
    city         TEXT,
    signup_date  DATE
);
CREATE TABLE products (
    product_id    INT PRIMARY KEY,
    product_name  TEXT NOT NULL,
    category      TEXT,
    unit_price    NUMERIC(10,2)
);
CREATE TABLE orders (
    order_id     INT PRIMARY KEY,
    customer_id  INT REFERENCES customers(customer_id),
    order_date   DATE NOT NULL,
    status       TEXT NOT NULL            -- 'completed' / 'cancelled'
);
CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id      INT REFERENCES orders(order_id),
    product_id    INT REFERENCES products(product_id),
    quantity      INT NOT NULL,
    unit_price    NUMERIC(10,2) NOT NULL
);

INSERT INTO customers
SELECT i, 'Customer ' || i,
       (ARRAY['Delhi','Mumbai','Bengaluru','Dubai','Riyadh'])[1 + (i % 5)],
       DATE '2024-10-01' + (i * 5)
FROM generate_series(1, 50) AS i;                 -- customers 46-50 never order

INSERT INTO products
SELECT i, 'Product ' || i,
       (ARRAY['Electronics','Apparel','Home','Sports'])[1 + (i % 4)],
       200 + ((i * 137) % 1800)
FROM generate_series(1, 20) AS i;

INSERT INTO orders
SELECT i, 1 + ((i * 37) % 45), DATE '2025-01-01' + ((i * 13) % 540),
       CASE WHEN i % 25 = 0 THEN 'cancelled' ELSE 'completed' END
FROM generate_series(1, 400) AS i;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT o.order_id, p.product_id, 1 + ((o.order_id + k) % 4), p.unit_price
FROM orders o
CROSS JOIN LATERAL generate_series(1, 1 + (o.order_id % 3)) AS k
JOIN products p ON p.product_id = 1 + ((o.order_id * k * 11) % 20);

-- Monthly Revenue (completed orders only)

SET search_path = retail;

SELECT
	DATE_TRUNC('month', o.order_date)::date AS month,
		COUNT(DISTINCT o.order_id) AS orders,
		SUM(oi.quantity * oi.unit_price) AS revenue
FROM orders o
JOIN order_items oi USING(order_id)
WHERE o.status = 'completed'
GROUP BY 1
ORDER BY 1;

-- Top 5 Products by Revenue
SELECT p.product_name, SUM(oi.quantity * oi.unit_price) AS Revenue
FROM order_items oi
JOIN orders o USING(order_id)
JOIN products p USING(product_id)
WHERE o.status = 'completed'
GROUP BY p.product_name
ORDER BY Revenue DESC
LIMIT 5;

-- Category revenue and % share of total
SELECT category, revenue,
		ROUND(100.0 * revenue/SUM(revenue) OVER(),2) AS pct_of_total
FROM (
	SELECT p.category, SUM(oi.quantity * oi.unit_price) AS revenue
	FROM order_items oi
	JOIN orders o USING(order_id)
	JOIN products p USING(product_id)
	WHERE o.status = 'completed'
	GROUP BY p.category) t
	ORDER BY revenue DESC;

-- Customers who never placed an order
SELECT c.cust_id, c.name, c.city
FROM customers c
LEFT JOIN orders o ON o.cust_id = c.cust_id
WHERE o.order_id IS NULL;

-- Month-over-month Revenue Growth
WITH monthly AS (
	SELECT date_trunc('month',o.order_date):: date AS month,
		   SUM(oi.quantity * oi.unit_price) AS revenue
	FROM orders o JOIN order_items oi USING (order_id)
	WHERE o.status = 'completed'
	GROUP BY 1
)
SELECT month, revenue,
		LAG(revenue) OVER(ORDER BY month) AS prev_revenue,
		ROUND(100.0 * (revenue - LAG(revenue) OVER(ORDER BY month))/NULLIF(LAG(revenue) OVER
		(ORDER BY month),0),2) AS mom_growth_pct
FROM monthly
ORDER BY month;

-- Average order value per customer, ranked

WITH order_totals AS (
	SELECT o.order_id, o.cust_id, SUM(oi.quantity * oi.unit_price) AS order_value
	FROM orders o JOIN order_items oi USING (order_id)
	WHERE o.status = 'completed'
	GROUP BY o.order_id, o.cust_id
)
SELECT cust_id,
	   COUNT(*) AS orders,
	   ROUND(AVG(order_value),2) AS avg_order_value,
	   RANK() OVER (ORDER BY AVG(order_value) DESC) AS value_rank
FROM order_totals
GROUP BY cust_id
ORDER BY value_rank
LIMIT 10;