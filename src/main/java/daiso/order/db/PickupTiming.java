package daiso.order.db;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;

/** Optional pickup timestamps stored as Korean wall time in MySQL DATETIME. */
public final class PickupTiming {
    private PickupTiming() {}

    public static boolean available(Connection db) throws SQLException {
        String sql = "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE() "
                + "AND table_name='orders' AND column_name IN ('pickup_ready_at','pickup_completed_at')";
        try (PreparedStatement query=db.prepareStatement(sql); ResultSet row=query.executeQuery()) {
            return row.next() && row.getInt(1)==2;
        }
    }
}
