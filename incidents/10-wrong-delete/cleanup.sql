-- Delete the orders of the load test: office chairs (1) and desk lamps (3)
DELETE FROM orders
WHERE customer = 'Load test' AND product_id = 1 OR product_id = 3;
