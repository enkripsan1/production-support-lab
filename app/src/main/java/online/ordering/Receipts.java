package online.ordering;

import java.io.IOException;
import java.lang.ref.SoftReference;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ClassPathResource;
import org.springframework.stereotype.Component;
import org.springframework.web.util.HtmlUtils;

/**
 * Printable receipts. Switched off unless RECEIPTS=on.
 * Finished receipts stay in memory, so opening one again is quick. They are soft references:
 * Java may remove them when it needs memory. A higher limit (-Xmx) means more are kept.
 */
@Component
public class Receipts {

    private final boolean on;
    private final OrderStore store;
    private final String picture;
    private final Map<Long, SoftReference<byte[]>> recent = new ConcurrentHashMap<>();

    public Receipts(@Value("${RECEIPTS:off}") String setting, OrderStore store) throws IOException {
        this.on = "on".equals(setting);
        this.store = store;
        this.picture = on ? Base64.getEncoder().encodeToString(
                new ClassPathResource("receipt-header.jpg").getContentAsByteArray()) : "";
    }

    public boolean on() {
        return on;
    }

    public Optional<byte[]> page(long id) {
        if (!on) {
            return Optional.empty();
        }
        SoftReference<byte[]> kept = recent.get(id);
        byte[] page = kept == null ? null : kept.get();
        if (page != null) {
            return Optional.of(page);
        }
        return store.find(id).map(o -> {
            byte[] made = html(o).getBytes(StandardCharsets.UTF_8);
            recent.put(id, new SoftReference<>(made));
            return made;
        });
    }

    private String html(OrderController.Order o) {
        return """
                <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Receipt %d</title>
                <style>body{font:18px/1.6 system-ui,sans-serif;max-width:34rem;margin:2rem auto;padding:0 1rem;color:#1c2733}
                img{width:100%%;border-radius:6px}td{padding:.3rem 2rem .3rem 0}</style></head><body>
                <img alt="" src="data:image/jpeg;base64,%s">
                <h1>Receipt</h1><table>
                <tr><td>Order</td><td>%d</td></tr><tr><td>Customer</td><td>%s</td></tr>
                <tr><td>Product</td><td>%d x %s</td></tr><tr><td>Total</td><td>$%s</td></tr></table>
                <p>Training site. No real orders or payments.</p></body></html>
                """.formatted(o.id(), picture, o.id(), HtmlUtils.htmlEscape(o.customer()),
                o.quantity(), HtmlUtils.htmlEscape(o.product()), o.total());
    }
}
