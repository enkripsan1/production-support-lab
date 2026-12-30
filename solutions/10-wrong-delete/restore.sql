-- Puts the missing orders back. Run it with finish=ROLLBACK first: it shows the numbers, and changes nothing.
BEGIN;

\echo 'From the backup:'
INSERT INTO orders OVERRIDING SYSTEM VALUE
SELECT b.* FROM orders_from_backup b
WHERE b.customer <> 'Load test'
  AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = b.id);

\echo 'From the invoices:'
INSERT INTO orders (id, customer, product_id, quantity, total, created_at) OVERRIDING SYSTEM VALUE
SELECT i.id, i.customer, p.id, i.quantity, i.total, i.created_at
FROM orders_from_invoices i JOIN products p ON p.name = i.product
WHERE i.customer <> 'Load test'
  AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = i.id);

:finish;
