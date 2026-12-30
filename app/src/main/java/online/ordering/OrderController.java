package online.ordering;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.io.UncheckedIOException;
import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.NestedRuntimeException;
import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.TransactionException;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api")
public class OrderController {

    private static final Logger log = LoggerFactory.getLogger(OrderController.class);
    private final OrderStore store;
    private final Receipts receipts;

    public OrderController(OrderStore store, Receipts receipts) {
        this.store = store;
        this.receipts = receipts;
    }

    public record NewOrder(@NotBlank @Size(max = 100) String customer,
                           @Min(1) long productId,
                           @Min(1) @Max(20) int quantity) {}

    public record Product(long id, String name, BigDecimal price) {}

    public record Order(long id, String customer, String product, int quantity,
                        BigDecimal total, String createdAt) {}

    @GetMapping("/products")
    public List<Product> products() {
        return store.products();
    }

    @PostMapping("/orders")
    public ResponseEntity<?> create(@Valid @RequestBody NewOrder request) {
        log.debug("Creating order: {}", request);
        return store.create(request)
                .<ResponseEntity<?>>map(o -> {
                    log.info("Order {} saved, total {}", o.id(), o.total());
                    ResponseEntity.BodyBuilder response = ResponseEntity.status(HttpStatus.CREATED);
                    if (receipts.on()) {
                        response.header("Receipt", "/api/orders/" + o.id() + "/receipt");
                    }
                    return response.body(o);
                })
                .orElseGet(() -> ResponseEntity.badRequest().body(Map.of("error", "Unknown product")));
    }

    @GetMapping("/orders/{id}")
    public ResponseEntity<Order> find(@PathVariable long id) {
        return ResponseEntity.of(store.find(id));
    }

    @GetMapping(value = "/orders/{id}/receipt", produces = "text/html")
    public ResponseEntity<byte[]> receipt(@PathVariable long id) {
        return ResponseEntity.of(receipts.page(id));
    }

    /** The user sees a short message. The full error goes to the log. */
    @ExceptionHandler({DataAccessException.class, TransactionException.class})
    public ResponseEntity<Map<String, String>> databaseError(NestedRuntimeException e) {
        log.error("Database error: {}", e.getMostSpecificCause().getMessage(), e);
        return failed();
    }

    @ExceptionHandler(UncheckedIOException.class)
    public ResponseEntity<Map<String, String>> fileError(UncheckedIOException e) {
        log.error("Could not save the invoice: {}", e.getCause().getMessage(), e);
        return failed();
    }

    private static ResponseEntity<Map<String, String>> failed() {
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(Map.of("error", "We could not complete your request. Please try again later."));
    }
}
