package online.ordering;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class OrderStore {

    private static final String SELECT_ORDER = """
            SELECT o.id, o.customer, p.name AS product, o.quantity, o.total,
                   o.created_at::text AS created_at
            FROM orders o JOIN products p ON p.id = o.product_id
            WHERE o.id = :id
            """;

    private final JdbcClient db;
    private final InvoiceFiles invoices;

    public OrderStore(JdbcClient db, InvoiceFiles invoices) {
        this.db = db;
        this.invoices = invoices;
    }

    public List<OrderController.Product> products() {
        return db.sql("SELECT id, name, price FROM products ORDER BY id")
                .query(OrderController.Product.class).list();
    }

    /** An order without its invoice is not kept: if the file cannot be saved, the order is undone. */
    @Transactional
    public Optional<OrderController.Order> create(OrderController.NewOrder r) {
        return db.sql("""
                        INSERT INTO orders (customer, product_id, quantity, total)
                        SELECT :customer, id, :quantity, price * :quantity
                        FROM products WHERE id = :productId
                        RETURNING id
                        """)
                .param("customer", r.customer())
                .param("quantity", r.quantity())
                .param("productId", r.productId())
                .query(Long.class).optional()
                .flatMap(this::find)
                .map(o -> {
                    invoices.save(o);
                    return o;
                });
    }

    public Optional<OrderController.Order> find(long id) {
        return db.sql(SELECT_ORDER).param("id", id)
                .query(OrderController.Order.class).optional();
    }

    /** Every sale from the first date up to, but not including, the last date. */
    public List<SalesReport.Sale> sales(LocalDate from, LocalDate to) {
        return db.sql("SELECT created_at::date AS day, total FROM orders WHERE created_at >= :from AND created_at < :to")
                .param("from", from).param("to", to)
                .query(SalesReport.Sale.class).list();
    }
}
