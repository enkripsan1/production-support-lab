package online.ordering;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/** Saves one invoice file per order. Switched off unless INVOICE_DIR is set. */
@Component
public class InvoiceFiles {

    private final String dir;

    public InvoiceFiles(@Value("${INVOICE_DIR:}") String dir) {
        this.dir = dir;
    }

    public void save(OrderController.Order o) {
        if (dir.isBlank()) {
            return;
        }
        try {
            Files.writeString(Path.of(dir, "invoice-" + o.id() + ".txt"),
                    "Invoice %d%n%s%n%d x %s%nTotal: $%s%n".formatted(
                            o.id(), o.customer(), o.quantity(), o.product(), o.total()));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
