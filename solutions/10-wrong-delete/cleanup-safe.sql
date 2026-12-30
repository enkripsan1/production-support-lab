-- Deletes the orders of the load test, but only if it's exactly 40. With any other number, nothing is deleted.
DO $$
DECLARE
  expected int := 40;
  deleted  int;
BEGIN
  DELETE FROM orders
  WHERE customer = 'Load test' AND (product_id = 1 OR product_id = 3);
  GET DIAGNOSTICS deleted = ROW_COUNT;
  IF deleted <> expected THEN
    RAISE EXCEPTION 'Stopped: % rows instead of %. Nothing was deleted.', deleted, expected;
  END IF;
  RAISE NOTICE '% rows deleted.', deleted;
END $$;
