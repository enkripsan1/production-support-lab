package online.ordering;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** The finance team's report: sales for each week. Switched off unless REPORTS=on. */
@RestController
public class SalesReport {

    public record Sale(LocalDate day, BigDecimal total) {}

    public record Week(LocalDate starts, BigDecimal sales) {}

    private final boolean on;
    private final OrderStore store;

    public SalesReport(@Value("${REPORTS:off}") String setting, OrderStore store) {
        this.on = "on".equals(setting);
        this.store = store;
    }

    @GetMapping("/api/reports/weekly-sales")
    public ResponseEntity<List<Week>> weeklySales(@RequestParam LocalDate from, @RequestParam LocalDate to) {
        if (!on || !from.isBefore(to)) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.ok(weeks(store.sales(from, to), from, to));
    }

    /** One line for each week that has sales. */
    static List<Week> weeks(List<Sale> sales, LocalDate from, LocalDate to) {
        List<Week> weeks = new ArrayList<>();
        for (LocalDate week = from; !week.equals(to); week = week.plusWeeks(1)) {
            BigDecimal total = weekTotal(sales, week, week.plusWeeks(1));
            if (total.signum() > 0) {
                weeks.add(new Week(week, total));
            }
        }
        return weeks;
    }

    private static BigDecimal weekTotal(List<Sale> sales, LocalDate start, LocalDate end) {
        BigDecimal total = BigDecimal.ZERO;
        for (Sale sale : sales) {
            if (!sale.day().isBefore(start) && sale.day().isBefore(end)) {
                total = total.add(sale.total());
            }
        }
        return total;
    }
}
