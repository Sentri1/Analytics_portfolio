/* 
output logic: CORR() Correlation of sales and discount
>0 → sells more with discount
0 → no relationship
<0 → discounts don’t matter
*/

WITH sales_normalized AS (
    SELECT
        s.product_id,
        p.category,
        s.discount_pct,
        SUM(s.quantity) AS qty_sold
    FROM ecommerce_analytics.bronze.fact_sales s
    JOIN ecommerce_analytics.bronze.dim_products p
        ON s.product_id = p.product_id
    GROUP BY s.product_id, p.category, s.discount_pct)
SELECT
    product_id,
    category,
    CORR(discount_pct, qty_sold) AS price_elasticity
FROM sales_normalized
GROUP BY product_id, category
ORDER BY price_elasticity DESC;