SELECT b.name AS customer, last.created_at::date AS last_order, last.total
FROM business_customers b
CROSS JOIN LATERAL (
    SELECT created_at, total FROM orders
    WHERE customer = b.name
    ORDER BY created_at DESC LIMIT 1
) last
ORDER BY last.created_at LIMIT 10;
