package online.ordering;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.Optional;
import javax.sql.DataSource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/** "Where is my order?" Customers type their order number. Switched off unless DELIVERY=on. */
@RestController
public class DeliveryStatus {

    public record Delivery(long order, LocalDate arrives) {}

    private final boolean on;
    private final DataSource database;

    public DeliveryStatus(@Value("${DELIVERY:off}") String setting, DataSource database) {
        this.on = "on".equals(setting);
        this.database = database;
    }

    @GetMapping("/api/delivery/{order}")
    public ResponseEntity<Delivery> delivery(@PathVariable long order) throws SQLException {
        return on ? ResponseEntity.of(find(order)) : ResponseEntity.notFound().build();
    }

    /** An order arrives three days after it is placed. */
    private Optional<Delivery> find(long order) throws SQLException {
        Connection connection = database.getConnection();
        PreparedStatement query = connection.prepareStatement(
                "SELECT created_at::date + 3 AS arrives FROM orders WHERE id = ?");
        query.setLong(1, order);
        ResultSet found = query.executeQuery();
        if (!found.next()) {
            return Optional.empty();
        }
        Delivery delivery = new Delivery(order, found.getObject("arrives", LocalDate.class));
        connection.close();
        return Optional.of(delivery);
    }
}
