package daiso.product.controller;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.Set;
import javax.servlet.http.HttpServletRequest;

public final class StoreManagerPeriod {
    static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    public final String preset;
    public final LocalDate first;
    public final LocalDate last;

    StoreManagerPeriod(HttpServletRequest request) {
        LocalDate today = LocalDate.now(SEOUL);
        String value = ProductQueries.text(request, "period", 8);
        preset = value.isEmpty() ? "7" : value;
        if (!Set.of("1", "7", "30", "90", "custom").contains(preset)) throw new IllegalArgumentException();
        first = "custom".equals(preset) ? parse(request, "start") : today.minusDays(Integer.parseInt(preset) - 1L);
        last = "custom".equals(preset) ? parse(request, "end") : today;
        if (first.isAfter(last) || first.isBefore(LocalDate.of(1900, 1, 1)) || last.isAfter(today)
                || ChronoUnit.DAYS.between(first, last) >= 366) throw new IllegalArgumentException();
    }

    private static LocalDate parse(HttpServletRequest request, String name) {
        String value = ProductQueries.text(request, name, 10);
        if (!value.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}")) throw new IllegalArgumentException();
        try {
            return LocalDate.parse(value);
        } catch (java.time.DateTimeException invalid) {
            throw new IllegalArgumentException(invalid);
        }
    }

    public LocalDateTime start() { return first.atStartOfDay(); }
    public LocalDateTime end() { return last.plusDays(1).atStartOfDay(); }
    public boolean hourly() { return first.equals(last); }
    LocalDateTime previousStart() { return start().minusDays(ChronoUnit.DAYS.between(start(), end())); }
}
