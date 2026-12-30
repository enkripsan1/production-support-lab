package online.ordering;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** The sales team's report: business customers who have not ordered for the longest time. Switched off unless QUIET_REPORT=on. */
@RestController
public class QuietCustomers {

    public record Quiet(String customer, LocalDate lastOrder, BigDecimal total) {}

    private final boolean on;
    private final JdbcClient db;

    public QuietCustomers(@Value("${QUIET_REPORT:off}") String setting, JdbcClient db) {
        this.on = "on".equals(setting);
        this.db = db;
    }

    /** Finds the last order of every business customer, and returns the ten oldest. */
    @GetMapping("/api/reports/quiet-customers")
    public ResponseEntity<List<Quiet>> quietCustomers() {
        if (!on) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.ok(db.sql("""
                        SELECT b.name AS customer, last.created_at::date AS last_order, last.total
                        FROM business_customers b
                        CROSS JOIN LATERAL (
                            SELECT created_at, total FROM orders
                            WHERE customer = b.name
                            ORDER BY created_at DESC LIMIT 1
                        ) last
                        ORDER BY last.created_at LIMIT 10
                        """)
                .query(Quiet.class).list());
    }
}
