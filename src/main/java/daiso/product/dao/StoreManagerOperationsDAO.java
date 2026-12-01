package daiso.product.dao;

import daiso.order.db.PickupTiming;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Read models for the store manager. All queries take the authenticated store assignment. */
public final class StoreManagerOperationsDAO {
    private static final String PICKUPS = " FROM orders o LEFT JOIN payment_attempts p ON p.payment_id = "
            + "(SELECT MAX(p2.payment_id) FROM payment_attempts p2 WHERE p2.order_id=o.order_id) "
            + "LEFT JOIN order_returns r ON r.order_id=o.order_id "
            + "WHERE o.fulfillment_type='PICKUP' AND o.pickup_store_id=?";
    private static final String ACTIVE = "o.status='PAID' AND o.canceled_at IS NULL AND p.status='APPROVED'";
    private static final String SOLD = "o.status IN ('PAID','CANCELLED','REFUNDED') AND p.approved_at IS NOT NULL";
    private static final String CANCELLED = "(o.status='CANCELLED' OR o.status='REFUNDED')";
    private static final String CLOSED_DATE = "CASE WHEN o.status='REFUNDED' AND r.status='REFUNDED' "
            + "THEN r.processed_at ELSE o.canceled_at END";

    public enum PickupState {
        ALL("전체", "(" + ACTIVE + " OR " + CANCELLED + ")"),
        WAITING("준비 대기", ACTIVE + " AND o.pickup_status IS NULL"),
        READY("수령 대기", ACTIVE + " AND o.pickup_status='READY'"),
        PICKED_UP("수령 완료", ACTIVE + " AND o.pickup_status='PICKED_UP'"),
        CLOSED("취소·환불", CANCELLED);

        public final String label;
        private final String where;
        PickupState(String label, String where) { this.label = label; this.where = where; }
    }

    public static final class PickupTotals {
        public final long waiting, ready, closedToday;
        public final Long completedToday;
        PickupTotals(ResultSet row,Long completedToday) throws SQLException {
            this.completedToday=completedToday;
            waiting = row.getLong(1);
            ready = row.getLong(2);
            closedToday = row.getLong(3);
        }
    }

    public PickupTotals pickupTotals(Connection connection, String store, LocalDateTime today) throws SQLException {
        Long completed=pickupCompleted(connection,store,today,today.plusDays(1));
        String sql = "SELECT COUNT(CASE WHEN " + PickupState.WAITING.where + " THEN 1 END),"
                + "COUNT(CASE WHEN " + PickupState.READY.where + " THEN 1 END),"
                + "COUNT(CASE WHEN " + CANCELLED + " AND (" + CLOSED_DATE + ")>=? AND (" + CLOSED_DATE + ")<? THEN 1 END)"
                + PICKUPS;
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            query.setObject(1, today);
            query.setObject(2, today.plusDays(1));
            query.setString(3, store);
            try (ResultSet row = query.executeQuery()) { row.next(); return new PickupTotals(row,completed); }
        }
    }

    public static final class PickupQuery {
        public final PickupState state;
        public final LocalDateTime start, end;
        public final String keyword;
        public final boolean oldest, closedToday, completedToday;

        public PickupQuery(PickupState state, LocalDateTime start, LocalDateTime end, String keyword,
                boolean oldest, boolean closedToday) {
            this(state,start,end,keyword,oldest,closedToday,false);
        }

        public PickupQuery(PickupState state,LocalDateTime start,LocalDateTime end,String keyword,
                boolean oldest,boolean closedToday,boolean completedToday) {
            this.completedToday=completedToday;
            this.state = state;
            this.start = start;
            this.end = end;
            this.keyword = keyword;
            this.oldest = oldest;
            this.closedToday = closedToday;
        }

        String scope(boolean timing) {
            String date = closedToday ? "(" + CLOSED_DATE + ")" : completedToday
                    ? (timing ? "o.pickup_completed_at" : "NULL") : "o.created_at";
            return PICKUPS + (completedToday ? "" : " AND (" + state.where + ")")
                    + (start == null ? "" : " AND " + date + ">=? AND " + date + "<?")
                    + (keyword.isEmpty() ? "" : " AND (LOCATE(?,o.order_no)>0 OR EXISTS (SELECT 1 FROM order_items q "
                        + "WHERE q.order_id=o.order_id AND LOCATE(?,q.product_name)>0))");
        }

        int bind(PreparedStatement query, String store) throws SQLException {
            int index = 1;
            query.setString(index++, store);
            if (start != null) { query.setObject(index++, start); query.setObject(index++, end); }
            if (!keyword.isEmpty()) { query.setString(index++, keyword); query.setString(index++, keyword); }
            return index;
        }
    }

    public long countPickups(Connection connection, String store, PickupQuery filter) throws SQLException {
        try (PreparedStatement query = connection.prepareStatement("SELECT COUNT(*)" + filter.scope(PickupTiming.available(connection)))) {
            filter.bind(query, store);
            try (ResultSet row = query.executeQuery()) { row.next(); return row.getLong(1); }
        }
    }

    public static final class Pickup {
        public final String number, recipient, status, pickupStatus;
        public final long amount;
        public final LocalDateTime created, approved, closed, prepared, completed;
        public final List<Item> items = new ArrayList<>();

        Pickup(ResultSet row) throws SQLException {
            number = row.getString("order_no");
            String name = row.getString("recipient");
            recipient = name == null || name.isBlank() ? "미기록" : new String(Character.toChars(name.codePointAt(0))) + "**";
            status = row.getString("status");
            pickupStatus = row.getString("pickup_status");
            amount = row.getLong("total_amount");
            created = row.getObject("created_at", LocalDateTime.class);
            approved = row.getObject("approved_at", LocalDateTime.class);
            closed = row.getObject("closed_at", LocalDateTime.class);
            prepared = row.getObject("pickup_ready_at",LocalDateTime.class);
            completed = row.getObject("pickup_completed_at",LocalDateTime.class);
        }

        public long quantity() { return items.stream().mapToLong(item -> item.quantity).sum(); }
        public boolean waiting() { return "PAID".equals(status) && pickupStatus == null; }
        public String label() {
            switch (status) {
                case "CANCELLED": return "취소 완료";
                case "REFUNDED": return "환불 완료";
                default: return "PICKED_UP".equals(pickupStatus) ? "수령 완료" : "READY".equals(pickupStatus) ? "수령 대기" : "준비 대기";
            }
        }
    }

    public Long pickupCompleted(Connection connection, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        if (!PickupTiming.available(connection)) return null;
        String sql = "SELECT COUNT(*) FROM orders WHERE fulfillment_type='PICKUP' AND pickup_store_id=? "
                + "AND pickup_completed_at>=? AND pickup_completed_at<?";
        try (PreparedStatement query=connection.prepareStatement(sql)) {
            period(query,store,start,end);
            try (ResultSet row=query.executeQuery()) { row.next(); return row.getLong(1); }
        }
    }

    public static final class PickupDurations {
        public final Long preparedSeconds, waitingSeconds;
        public final long preparedSamples, waitingSamples;

        PickupDurations(ResultSet row) throws SQLException {
            preparedSeconds=row.getObject(1,Long.class);
            preparedSamples=row.getLong(2);
            waitingSeconds=row.getObject(3,Long.class);
            waitingSamples=row.getLong(4);
        }
    }

    public PickupDurations pickupDurations(Connection connection, String store, LocalDateTime start,
            LocalDateTime end) throws SQLException {
        if (!PickupTiming.available(connection)) return null;
        String sql="SELECT ROUND(AVG(prep)),COUNT(prep),ROUND(AVG(waiting)),COUNT(waiting) FROM ("
                + "SELECT CASE WHEN o.pickup_ready_at>=? AND o.pickup_ready_at<? AND p.approved_at<=o.pickup_ready_at "
                + "THEN TIMESTAMPDIFF(SECOND,p.approved_at,o.pickup_ready_at) END AS prep,"
                + "CASE WHEN o.pickup_completed_at>=? AND o.pickup_completed_at<? AND o.pickup_ready_at<=o.pickup_completed_at "
                + "THEN TIMESTAMPDIFF(SECOND,o.pickup_ready_at,o.pickup_completed_at) END AS waiting"
                + PICKUPS + " AND ((o.pickup_ready_at>=? AND o.pickup_ready_at<?) "
                + "OR (o.pickup_completed_at>=? AND o.pickup_completed_at<?))) timing";
        try (PreparedStatement query=connection.prepareStatement(sql)) {
            query.setObject(1,start);
            query.setObject(2,end);
            query.setObject(3,start);
            query.setObject(4,end);
            query.setString(5,store);
            query.setObject(6,start);
            query.setObject(7,end);
            query.setObject(8,start);
            query.setObject(9,end);
            try (ResultSet row=query.executeQuery()) { row.next(); return new PickupDurations(row); }
        }
    }


    public static final class Item {
        public final String name, image;
        public final int quantity, price;
        Item(ResultSet row) throws SQLException {
            name = row.getString("product_name");
            image = row.getString("product_image");
            quantity = row.getInt("quantity");
            price = row.getInt("unit_price");
        }
    }

    public List<Pickup> pickups(Connection connection, String store, PickupQuery filter, int limit, int offset) throws SQLException {
        String direction = filter.oldest ? " ASC" : " DESC";
        String order = " ORDER BY o.created_at" + direction + ", o.order_id" + direction;
        boolean timing=PickupTiming.available(connection);
        String dates=timing?",o.pickup_ready_at,o.pickup_completed_at":",NULL AS pickup_ready_at,NULL AS pickup_completed_at";
        String sql = "WITH selected AS (SELECT o.order_id,o.order_no,o.recipient,o.status,o.pickup_status,o.total_amount,"
                + "o.created_at,p.approved_at," + CLOSED_DATE + " AS closed_at" + dates + filter.scope(timing)
                + order + " LIMIT ? OFFSET ?) SELECT o.*,i.product_name,i.product_image,i.quantity,i.unit_price "
                + "FROM selected o LEFT JOIN order_items i ON i.order_id=o.order_id"
                + order + ",i.order_item_id";
        Map<Long, Pickup> result = new LinkedHashMap<>();
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            int index = filter.bind(query, store);
            query.setInt(index, limit);
            query.setInt(index + 1, offset);
            try (ResultSet rows = query.executeQuery()) {
                while (rows.next()) {
                    long key = rows.getLong("order_id");
                    Pickup pickup = result.get(key);
                    if (pickup == null) {
                        pickup = new Pickup(rows);
                        result.put(key, pickup);
                    }
                    if (rows.getString("product_name") != null) pickup.items.add(new Item(rows));
                }
            }
        }
        return List.copyOf(result.values());
    }

    public static final class Trend {
        public final String label;
        public final long total, secondary;
        Trend(String label, long total, long secondary) {
            this.label = label;
            this.total = total;
            this.secondary = secondary;
        }
    }

    public List<Trend> salesTrend(Connection connection, String store, LocalDateTime start, LocalDateTime end,
            boolean hourly) throws SQLException {
        String sql = "SELECT DATE_FORMAT(p.approved_at,'" + (hourly ? "%H:00" : "%Y-%m-%d") + "') AS bucket,"
                + "SUM(o.subtotal_amount),SUM(CASE WHEN o.status='PAID' THEN o.subtotal_amount ELSE 0 END)"
                + PICKUPS + " AND " + SOLD + " AND p.approved_at>=? AND p.approved_at<? GROUP BY bucket ORDER BY bucket";
        return trend(connection, sql, store, start, end);
    }

    public List<Trend> salesActivity(Connection db,String store,LocalDateTime start,LocalDateTime end,boolean hourly,boolean refunds)
            throws SQLException {
        String date=hourly?"%H:00":"%Y-%m-%d";
        String sql=refunds
                ? "SELECT DATE_FORMAT(r.processed_at,'"+date+"') AS bucket,SUM(r.refund_amount),0"
                    +PICKUPS+" AND o.status='REFUNDED' AND r.status='REFUNDED' AND r.processed_at>=? AND r.processed_at<?"
                : "SELECT DATE_FORMAT(p.approved_at,'"+date+"') AS bucket,SUM(i.quantity),0"
                    +" FROM orders o JOIN payment_attempts p ON p.payment_id=(SELECT MAX(p2.payment_id) FROM payment_attempts p2 WHERE p2.order_id=o.order_id)"
                    +" JOIN order_items i ON i.order_id=o.order_id WHERE o.fulfillment_type='PICKUP' AND o.pickup_store_id=? AND "
                    +ACTIVE+" AND p.approved_at>=? AND p.approved_at<?";
        return trend(db,sql+" GROUP BY bucket ORDER BY bucket",store,start,end);
    }

    public List<Trend> orderTrend(Connection connection, String store, LocalDateTime start, LocalDateTime end,
            String bucket) throws SQLException {
        String expression;
        switch (bucket) {
            case "hour": expression = "DATE_FORMAT(o.created_at,'%H:00')"; break;
            case "weekday": expression = "WEEKDAY(o.created_at)"; break;
            default: expression = "DATE(o.created_at)";
        }
        return trend(connection, "SELECT " + expression + " AS bucket,COUNT(*),"
                + "COUNT(CASE WHEN o.pickup_status='PICKED_UP' AND o.status='PAID' THEN 1 END)" + PICKUPS
                + " AND o.created_at>=? AND o.created_at<? GROUP BY bucket ORDER BY bucket", store, start, end);
    }

    private List<Trend> trend(Connection connection, String sql, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        List<Trend> result = new ArrayList<>();
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            period(query, store, start, end);
            try (ResultSet rows = query.executeQuery()) {
                while (rows.next()) result.add(new Trend(rows.getString(1), rows.getLong(2), rows.getLong(3)));
            }
        }
        return result;
    }

    public static final class Performance {
        public final long orders, pickedUp, cancelled, refunded;
        public final Long averageOrder;
        Performance(ResultSet row) throws SQLException {
            orders = row.getLong(1);
            pickedUp = row.getLong(2);
            cancelled = row.getLong(3);
            refunded = row.getLong(4);
            averageOrder = row.getObject(5, Long.class);
        }
    }

    public Performance performance(Connection connection, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        String sql = "SELECT COUNT(*), COUNT(CASE WHEN o.pickup_status='PICKED_UP' AND o.status='PAID' THEN 1 END),"
                + "COUNT(CASE WHEN o.status='CANCELLED' THEN 1 END),COUNT(CASE WHEN o.status='REFUNDED' THEN 1 END),"
                + "ROUND(AVG(CASE WHEN p.approved_at IS NOT NULL AND o.status IN ('PAID','CANCELLED','REFUNDED') "
                + "THEN o.total_amount END))" + PICKUPS + " AND o.created_at>=? AND o.created_at<?";
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            period(query, store, start, end);
            try (ResultSet row = query.executeQuery()) { row.next(); return new Performance(row); }
        }
    }

    public long completedRefundTotal(Connection connection, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        String sql = "SELECT COALESCE(SUM(r.refund_amount),0)" + PICKUPS
                + " AND o.status='REFUNDED' AND r.status='REFUNDED' AND r.processed_at>=? AND r.processed_at<?";
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            period(query, store, start, end);
            try (ResultSet row = query.executeQuery()) { row.next(); return row.getLong(1); }
        }
    }

    private static final String SALES = "SELECT i.product_id,SUM(i.quantity) AS units,SUM(i.item_total) AS revenue,"
            + "MAX(i.product_name) AS ordered_name FROM order_items i JOIN orders o ON o.order_id=i.order_id "
            + "JOIN payment_attempts p ON p.payment_id=(SELECT MAX(p2.payment_id) FROM payment_attempts p2 WHERE p2.order_id=o.order_id) "
            + "WHERE o.fulfillment_type='PICKUP' AND o.pickup_store_id=? AND " + ACTIVE
            + " AND p.approved_at>=? AND p.approved_at<? GROUP BY i.product_id";

    public static final class Sale {
        public final String id, name, code, category;
        public final long units, revenue;
        public final Integer stock;
        Sale(ResultSet row) throws SQLException {
            id = row.getString("product_id");
            name = row.getString("name");
            code = row.getString("product_code");
            category = row.getString("category");
            units = row.getLong("units");
            revenue = row.getLong("revenue");
            stock = row.getObject("quantity", Integer.class);
        }
    }

    public List<Sale> saleProducts(Connection connection, String store, LocalDateTime start, LocalDateTime end,
            String keyword, boolean quantity, boolean outOfStock, int limit, int offset) throws SQLException {
        String sql = "WITH sales AS (" + SALES + ") SELECT s.product_id,COALESCE(p.name,s.ordered_name) AS name,"
                + "p.product_code,c.name AS category,s.units,s.revenue,t.quantity FROM sales s "
                + "LEFT JOIN products p ON p.product_id=s.product_id LEFT JOIN categories c ON c.category_id=p.category_id "
                + "LEFT JOIN store_inventory t ON t.store_id=? AND t.product_id=s.product_id AND t.is_carried=1 "
                + "WHERE (LOCATE(?,COALESCE(p.name,s.ordered_name))>0 OR LOCATE(?,p.product_code)>0 OR LOCATE(?,s.product_id)>0)"
                + (outOfStock ? " AND t.quantity=0" : "")
                + " ORDER BY " + (quantity ? "s.units" : "s.revenue") + " DESC,s.product_id LIMIT ? OFFSET ?";
        List<Sale> result = new ArrayList<>();
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            period(query, store, start, end);
            query.setString(4, store);
            for (int index = 5; index <= 7; index++) query.setString(index, keyword);
            query.setInt(8, limit);
            query.setInt(9, offset);
            try (ResultSet rows = query.executeQuery()) {
                while (rows.next()) result.add(new Sale(rows));
            }
        }
        return result;
    }

    public List<Trend> saleCategories(Connection connection, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        return trend(connection, "WITH RECURSIVE sales AS (" + SALES + "), roots AS ("
                + "SELECT category_id,category_id AS root_id,name FROM categories WHERE parent_id IS NULL UNION ALL "
                + "SELECT c.category_id,r.root_id,r.name FROM categories c JOIN roots r ON c.parent_id=r.category_id) "
                + "SELECT COALESCE(r.name,'분류 없음'),SUM(s.revenue),SUM(s.units) FROM sales s "
                + "LEFT JOIN products p ON p.product_id=s.product_id LEFT JOIN roots r ON r.category_id=p.category_id "
                + "GROUP BY r.root_id,r.name ORDER BY 2 DESC,1", store, start, end);
    }

    public List<Trend> inventoryCategories(Connection connection, String store) throws SQLException {
        String sql = "WITH RECURSIVE roots AS (SELECT category_id,category_id AS root_id,name FROM categories "
                + "WHERE parent_id IS NULL UNION ALL SELECT c.category_id,r.root_id,r.name FROM categories c "
                + "JOIN roots r ON c.parent_id=r.category_id) SELECT COALESCE(r.name,'분류 없음'),COUNT(*),SUM(i.quantity) "
                + "FROM store_inventory i JOIN products p ON p.product_id=i.product_id LEFT JOIN roots r ON r.category_id=p.category_id "
                + "WHERE i.store_id=? AND i.is_carried=1 GROUP BY r.root_id,r.name ORDER BY 2 DESC,1";
        List<Trend> result = new ArrayList<>();
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            query.setString(1, store);
            try (ResultSet rows = query.executeQuery()) {
                while (rows.next()) result.add(new Trend(rows.getString(1), rows.getLong(2), rows.getLong(3)));
            }
        }
        return result;
    }

    public List<Trend> noSales(Connection connection, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        String sql = "WITH sales AS (" + SALES + ") SELECT p.name,i.quantity,0 FROM store_inventory i "
                + "JOIN products p ON p.product_id=i.product_id LEFT JOIN sales s ON s.product_id=i.product_id "
                + "WHERE i.store_id=? AND i.is_carried=1 AND s.product_id IS NULL ORDER BY i.quantity DESC,p.product_id LIMIT 10";
        List<Trend> result = new ArrayList<>();
        try (PreparedStatement query = connection.prepareStatement(sql)) {
            period(query, store, start, end);
            query.setString(4, store);
            try (ResultSet rows = query.executeQuery()) {
                while (rows.next()) result.add(new Trend(rows.getString(1), rows.getLong(2), 0));
            }
        }
        return result;
    }

    private static void period(PreparedStatement query, String store, LocalDateTime start, LocalDateTime end)
            throws SQLException {
        query.setString(1, store);
        query.setObject(2, start);
        query.setObject(3, end);
    }
}
