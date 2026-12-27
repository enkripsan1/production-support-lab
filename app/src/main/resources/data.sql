INSERT INTO products (id, name, price) VALUES
  (1, 'Office chair', 189.00),
  (2, 'Standing desk', 549.00),
  (3, 'Desk lamp', 45.50),
  (4, 'Monitor arm', 99.00)
ON CONFLICT (id) DO NOTHING;
