package daiso.product.dao;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

public final class StoreManagerDemoSalesDAO {
    private static final String REFUNDED = "SELECT sale_id,SUM(quantity) AS units,SUM(refund_amount) AS amount "
            + "FROM demo_offline_refunds GROUP BY sale_id";
    private static final String DEMO = " FROM demo_offline_sales ds LEFT JOIN (" + REFUNDED
            + ") dr ON dr.sale_id=ds.sale_id WHERE ds.store_id=? AND ds.sold_at>=? AND ds.sold_at<?";
    private static final String PICKUP = " FROM orders o JOIN order_items i ON i.order_id=o.order_id "
            + "JOIN payment_attempts pa ON pa.payment_id=(SELECT MAX(p2.payment_id) FROM payment_attempts p2 WHERE p2.order_id=o.order_id) "
            + "LEFT JOIN order_returns rr ON rr.order_id=o.order_id AND rr.status='REFUNDED' "
            + "WHERE o.pickup_store_id=? AND o.fulfillment_type='PICKUP' AND o.status IN ('PAID','CANCELLED','REFUNDED') "
            + "AND pa.approved_at>=? AND pa.approved_at<?";
    private static final String PICKUP_NET = "o.status='PAID' AND o.canceled_at IS NULL AND pa.status='APPROVED'";
    private static final String WHOLE_REFUND = "o.status='REFUNDED' AND rr.refund_amount IS NOT NULL";
    private static final String SINGLE_ITEM = "NOT EXISTS (SELECT 1 FROM order_items i2 WHERE i2.order_id=o.order_id AND i2.order_item_id<>i.order_item_id)";
    private static final String DEMO_NET = "ds.item_total-COALESCE(dr.amount,0)";
    private static final String ROOTS = "roots AS (SELECT category_id,category_id AS root_id,name FROM categories WHERE parent_id IS NULL "
            + "UNION ALL SELECT c.category_id,r.root_id,r.name FROM categories c JOIN roots r ON c.parent_id=r.category_id)";
    private static final String GROUPED =
            "SELECT product_id,MAX(recorded_name) AS recorded_name,SUM(units) AS units,SUM(gross) AS gross,"
            + "SUM(net) AS net,SUM(pickup) AS pickup,SUM(offline) AS offline,SUM(refund) AS refund,"
            + "SUM(unallocated) AS unallocated,SUM(offline_refund) AS offline_refund FROM sales GROUP BY product_id";

    public boolean available(Connection db) throws SQLException {
        String sql="SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() "
                + "AND table_name IN ('demo_offline_sales','demo_offline_refunds')";
        try(PreparedStatement query=db.prepareStatement(sql);ResultSet row=query.executeQuery()){
            return row.next() && row.getInt(1)==2;
        }
    }

    public static final class Totals {
        public final long gross, net, units, refunds;
        Totals(ResultSet row) throws SQLException {
            gross=row.getLong(1);net=row.getLong(2);units=row.getLong(3);refunds=row.getLong(4);
        }
    }

    public Totals totals(Connection db,String store,LocalDateTime start,LocalDateTime end) throws SQLException {
        String sql="SELECT SUM(ds.item_total),SUM("+DEMO_NET+"),SUM(ds.quantity-COALESCE(dr.units,0)),"
                + "(SELECT SUM(r.refund_amount) FROM demo_offline_refunds r JOIN demo_offline_sales s ON s.sale_id=r.sale_id "
                + "WHERE s.store_id=? AND r.refunded_at>=? AND r.refunded_at<?)" + DEMO;
        try(PreparedStatement query=db.prepareStatement(sql)){
            bind(query,1,store,start,end);
            bind(query,4,store,start,end);
            try(ResultSet row=query.executeQuery()){row.next();return new Totals(row);}
        }
    }

    public List<StoreManagerOperationsDAO.Trend> trend(Connection db,String store,LocalDateTime start,LocalDateTime end,
            boolean hourly) throws SQLException {
        String date=hourly?"%H:00":"%Y-%m-%d";
        String sql="SELECT DATE_FORMAT(ds.sold_at,'"+date+"') AS bucket,SUM(ds.item_total),SUM("+DEMO_NET+")"
                + DEMO + " GROUP BY bucket ORDER BY bucket";
        return trends(db,sql,store,start,end);
    }

    public List<StoreManagerOperationsDAO.Trend> activity(Connection db,String store,LocalDateTime start,
            LocalDateTime end,boolean hourly,boolean refunds) throws SQLException {
        String date=hourly?"%H:00":"%Y-%m-%d";
        String sql=refunds
                ? "SELECT DATE_FORMAT(r.refunded_at,'"+date+"') AS bucket,SUM(r.refund_amount),0"
                    +" FROM demo_offline_refunds r JOIN demo_offline_sales ds USING(sale_id)"
                    +" WHERE ds.store_id=? AND r.refunded_at>=? AND r.refunded_at<?"
                : "SELECT DATE_FORMAT(ds.sold_at,'"+date+"') AS bucket,SUM(ds.quantity-COALESCE(dr.units,0)),0"+DEMO;
        return trends(db,sql+" GROUP BY bucket ORDER BY bucket",store,start,end);
    }

    public static final class Product {
        public final String id,name,code,image,category;
        public final long units,gross,net,pickup,offline,refund,unallocated,offlineRefund;
        public final Integer stock;
        public final int price;
        public final Boolean carried;
        Product(ResultSet row) throws SQLException {
            id=row.getString("product_id");name=row.getString("name");code=row.getString("product_code");
            image=row.getString("image_url");category=row.getString("category");
            units=row.getLong("units");gross=row.getLong("gross");net=row.getLong("net");
            pickup=row.getLong("pickup");offline=row.getLong("offline");
            refund=row.getLong("refund");unallocated=row.getLong("unallocated");offlineRefund=row.getLong("offline_refund");
            stock=row.getObject("quantity",Integer.class);
            price=row.getInt("price");
            Object carriedValue=row.getObject("is_carried");
            carried=carriedValue==null?null:row.getBoolean("is_carried");
        }
    }

    private static String sales(boolean demo) {
        return "sales AS (SELECT i.product_id,i.product_name AS recorded_name,"
                + "IF("+PICKUP_NET+",i.quantity,0) AS units,i.item_total AS gross,"
                + "IF("+PICKUP_NET+",i.item_total,0) AS net,IF("+PICKUP_NET+",i.item_total,0) AS pickup,0 AS offline,"
                + "IF("+WHOLE_REFUND+" AND "+SINGLE_ITEM+",rr.refund_amount,0) AS refund,"
                + "IF("+WHOLE_REFUND+" AND NOT ("+SINGLE_ITEM+"),1,0) AS unallocated,0 AS offline_refund"
                + PICKUP + (demo ? " UNION ALL SELECT ds.product_id,NULL,ds.quantity-COALESCE(dr.units,0),ds.item_total,"
                    + DEMO_NET + ",0," + DEMO_NET + ",0,0,COALESCE(dr.amount,0)" + DEMO : "") + ")";
    }

    public List<Product> products(Connection db,String store,LocalDateTime start,LocalDateTime end,boolean demo,
            String keyword,String category,String exact,boolean quantity,int limit,int offset) throws SQLException {
        String sql="SELECT * FROM (WITH RECURSIVE "+sales(demo)+", "+ROOTS+", grouped AS ("+GROUPED+") "
                +"SELECT g.*,COALESCE(p.name,g.recorded_name,g.product_id) AS name,p.product_code,p.image_url,"
                +"r.name AS category,t.quantity,t.is_carried,p.price FROM grouped g LEFT JOIN products p ON p.product_id=g.product_id "
                +"LEFT JOIN roots r ON r.category_id=p.category_id "
                +"LEFT JOIN store_inventory t ON t.product_id=g.product_id AND t.store_id=? "
                +"WHERE (?='' OR r.root_id=?) AND (?='' OR g.product_id=?) AND (LOCATE(?,COALESCE(p.name,g.recorded_name,g.product_id))>0 "
                +"OR LOCATE(?,p.product_code)>0 OR LOCATE(?,g.product_id)>0) ORDER BY "
                +(quantity?"g.units":"g.net")+" DESC,g.product_id LIMIT ? OFFSET ?) result_rows ORDER BY "
                +(quantity?"units":"net")+" DESC,product_id";
        List<Product> result=new ArrayList<>();
        try(PreparedStatement query=db.prepareStatement(sql)){
            int index=bind(query,1,store,start,end);
            if(demo) index=bind(query,index,store,start,end);
            query.setString(index++,store);
            query.setString(index++,category);
            query.setString(index++,category);
            query.setString(index++,exact);
            query.setString(index++,exact);
            for(int i=0;i<3;i++) query.setString(index++,keyword);
            query.setInt(index++,limit);
            query.setInt(index,offset);
            try(ResultSet rows=query.executeQuery()){while(rows.next()) result.add(new Product(rows));}
        }
        return result;
    }

    public static final class Category {
        public final String id,name;
        public final long net;
        Category(ResultSet row) throws SQLException {id=row.getString(1);name=row.getString(2);net=row.getLong(3);}
    }

    public List<Category> categories(Connection db,String store,LocalDateTime start,LocalDateTime end,boolean demo)
            throws SQLException {
        String sql="SELECT * FROM (WITH RECURSIVE "+sales(demo)+", "+ROOTS+", grouped AS ("+GROUPED+") "
                +"SELECT COALESCE(r.root_id,''),COALESCE(r.name,'미분류'),SUM(g.net) FROM grouped g "
                +"LEFT JOIN products p ON p.product_id=g.product_id LEFT JOIN roots r ON r.category_id=p.category_id "
                +"GROUP BY r.root_id,r.name) result_rows ORDER BY 3 DESC,2";
        List<Category> result=new ArrayList<>();
        try(PreparedStatement query=db.prepareStatement(sql)){
            int index=bind(query,1,store,start,end);
            if(demo) bind(query,index,store,start,end);
            try(ResultSet row=query.executeQuery()){while(row.next()) result.add(new Category(row));}
        }
        return result;
    }

    public List<StoreManagerOperationsDAO.Trend> productTrend(Connection db,String store,LocalDateTime start,
            LocalDateTime end,boolean demo,String product,boolean hourly) throws SQLException {
        String date=hourly?"%H:00":"%Y-%m-%d";
        String sql="SELECT bucket,SUM(pickup),SUM(offline) FROM ("
                +"SELECT DATE_FORMAT(pa.approved_at,'"+date+"') AS bucket,IF("+PICKUP_NET+",i.item_total,0) AS pickup,0 AS offline"
                +PICKUP+" AND i.product_id=?"
                +(demo?" UNION ALL SELECT DATE_FORMAT(ds.sold_at,'"+date+"'),0,"+DEMO_NET+DEMO+" AND ds.product_id=?":"")
                +") channel GROUP BY bucket ORDER BY bucket";
        List<StoreManagerOperationsDAO.Trend> result=new ArrayList<>();
        try(PreparedStatement query=db.prepareStatement(sql)){
            int index=bind(query,1,store,start,end);
            query.setString(index++,product);
            if(demo){index=bind(query,index,store,start,end);query.setString(index,product);}
            try(ResultSet row=query.executeQuery()){
                while(row.next()) result.add(new StoreManagerOperationsDAO.Trend(row.getString(1),row.getLong(2),row.getLong(3)));
            }
        }
        return result;
    }

    private List<StoreManagerOperationsDAO.Trend> trends(Connection db,String sql,String store,LocalDateTime start,
            LocalDateTime end) throws SQLException {
        List<StoreManagerOperationsDAO.Trend> result=new ArrayList<>();
        try(PreparedStatement query=db.prepareStatement(sql)){
            bind(query,1,store,start,end);
            try(ResultSet row=query.executeQuery()){
                while(row.next()) result.add(new StoreManagerOperationsDAO.Trend(row.getString(1),row.getLong(2),row.getLong(3)));
            }
        }
        return result;
    }

    private static int bind(PreparedStatement query,int index,String store,LocalDateTime start,LocalDateTime end)
            throws SQLException {
        query.setString(index++,store);
        query.setObject(index++,start);
        query.setObject(index++,end);
        return index;
    }
}
