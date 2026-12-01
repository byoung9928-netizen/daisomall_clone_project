package daiso.product.dao;

import com.google.gson.Gson;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

public final class StoreManagerSettingsDAO {
    public static final List<String> FACILITIES=List.of("PARKING","ELEVATOR","ACCESSIBILITY","OTHER");
    private static final Gson JSON=new Gson();
    private static final ZoneId KST=ZoneId.of("Asia/Seoul");
    private static final DateTimeFormatter HM=DateTimeFormatter.ofPattern("HH:mm");

    public static final class Hours {
        public final String status, opens, closes;
        public Hours(String status,String opens,String closes) {
            if (!Set.of("UNKNOWN","CLOSED","OPEN").contains(status)) throw new IllegalArgumentException("운영 상태를 확인하세요.");
            this.status=status;
            this.opens="OPEN".equals(status) ? clock(opens) : "";
            this.closes="OPEN".equals(status) ? clock(closes) : "";
            if ("OPEN".equals(status) && this.opens.compareTo(this.closes)>=0) {
                throw new IllegalArgumentException("종료 시각은 시작 시각보다 늦어야 합니다. 자정을 넘는 운영은 지원하지 않습니다.");
            }
        }
        private static String clock(String value) {
            if (value==null || !value.matches("[0-9]{2}:[0-9]{2}")) throw new IllegalArgumentException("시작·종료 시각을 입력하세요.");
            try { return LocalTime.parse(value).format(HM); }
            catch(DateTimeParseException error){ throw new IllegalArgumentException("시각 형식이 올바르지 않습니다."); }
        }
        public boolean scheduled() { return !"UNKNOWN".equals(status); }
    }

    public static final class Profile {
        public String phone="", announcement="", pickupNote="", customerNote="";
        public final Map<Integer,Hours> weekly=new LinkedHashMap<>();
        public final Map<String,String> facilities=new LinkedHashMap<>();
        public final Map<String,Hours> exceptions=new LinkedHashMap<>();
        public transient final List<String[]> history = new ArrayList<>();

        public String operation() {
            LocalDate day=LocalDate.now(KST);
            Hours hours=exceptions.getOrDefault(day.toString(),weekly.get(day.getDayOfWeek().getValue()));
            if (hours==null) return "운영시간 미등록";
            if ("CLOSED".equals(hours.status)) return "오늘 휴무";
            LocalTime now=LocalTime.now(KST);
            return !now.isBefore(LocalTime.parse(hours.opens)) && now.isBefore(LocalTime.parse(hours.closes))
                    ? "영업 중" : "영업시간 외";
        }
    }

    public boolean available(Connection db) throws SQLException {
        String sql="SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() "
                + "AND table_name IN ('store_operating_profile','store_weekly_hours','store_special_hours','store_facilities','store_info_history')";
        try(PreparedStatement query=db.prepareStatement(sql);ResultSet row=query.executeQuery()){return row.next()&&row.getInt(1)==5;}
    }

    public Profile read(Connection db,String store,boolean history) throws SQLException {
        Profile result=new Profile();
        try(PreparedStatement query=select(db,"SELECT phone,announcement,pickup_note,customer_note FROM store_operating_profile WHERE store_id=?",store);
                ResultSet row=query.executeQuery()){
            if(row.next()) {
                result.phone=value(row.getString(1));
                result.announcement=value(row.getString(2));
                result.pickupNote=value(row.getString(3));
                result.customerNote=value(row.getString(4));
            }
        }
        try(PreparedStatement query=select(db,"SELECT weekday,is_closed,opens_at,closes_at FROM store_weekly_hours WHERE store_id=? ORDER BY weekday",store);
                ResultSet row=query.executeQuery()){
            while(row.next()) result.weekly.put(row.getInt(1),hours(row));
        }
        try(PreparedStatement query=select(db,"SELECT service_date,is_closed,opens_at,closes_at FROM store_special_hours WHERE store_id=? ORDER BY service_date",store);
                ResultSet row=query.executeQuery()){
            while(row.next()) result.exceptions.put(row.getString(1),hours(row));
        }
        try(PreparedStatement query=select(db,"SELECT facility_code,is_available FROM store_facilities WHERE store_id=? ORDER BY facility_code",store);
                ResultSet row=query.executeQuery()){
            while(row.next()) result.facilities.put(row.getString(1),row.getBoolean(2)?"YES":"NO");
        }
        if(history){
            String sql="SELECT COALESCE(m.login_id,h.actor_member_id),action,changed_at,before_value,after_value "
                    +"FROM store_info_history h LEFT JOIN members m ON m.member_id=h.actor_member_id "
                    +"WHERE h.store_id=? ORDER BY history_id DESC LIMIT 5";
            try(PreparedStatement query=select(db,sql,store);ResultSet row=query.executeQuery()){
                while(row.next()) result.history.add(new String[]{row.getString(1),row.getString(2),row.getString(3),
                    row.getString(4),row.getString(5)});
            }
        }
        return result;
    }

    private static Hours hours(ResultSet row) throws SQLException {
        if(row.getBoolean(2)) return new Hours("CLOSED","","");
        return new Hours("OPEN",row.getObject(3,LocalTime.class).format(HM),row.getObject(4,LocalTime.class).format(HM));
    }

    private static PreparedStatement select(Connection db,String sql,String store) throws SQLException {
        PreparedStatement query=db.prepareStatement(sql);
        query.setString(1,store);
        return query;
    }

    private static String value(String input) { return input==null?"":input; }

    public void save(Connection db,String store,String actor,Profile profile) throws SQLException {
        Profile before=read(db,store,false);
        execute(db,"INSERT INTO store_operating_profile(store_id,phone,announcement,pickup_note,customer_note) "
                +"VALUES (?,?,?,?,?) AS newer ON DUPLICATE KEY UPDATE phone=newer.phone,announcement=newer.announcement,"
                +"pickup_note=newer.pickup_note,customer_note=newer.customer_note",
                store,profile.phone,profile.announcement,profile.pickupNote,profile.customerNote);
        execute(db,"DELETE FROM store_weekly_hours WHERE store_id=?",store);
        for(Map.Entry<Integer,Hours> entry:profile.weekly.entrySet()) {
            Hours hours=entry.getValue();
            execute(db,"INSERT INTO store_weekly_hours(store_id,weekday,is_closed,opens_at,closes_at) VALUES(?,?,?,?,?)",
                    store,entry.getKey(),"CLOSED".equals(hours.status),time(hours.opens),time(hours.closes));
        }
        execute(db,"DELETE FROM store_facilities WHERE store_id=?",store);
        for(Map.Entry<String,String> entry:profile.facilities.entrySet()) {
            execute(db,"INSERT INTO store_facilities(store_id,facility_code,is_available) VALUES (?,?,?)",
                    store,entry.getKey(),"YES".equals(entry.getValue()));
        }
        audit(db,store,actor,"PROFILE",before,read(db,store,false));
    }

    public void special(Connection db,String store,String actor,LocalDate date,Hours hours) throws SQLException {
        Hours before=read(db,store,false).exceptions.get(date.toString());
        if (JSON.toJson(before).equals(JSON.toJson(hours))) return;
        if (hours==null) execute(db,"DELETE FROM store_special_hours WHERE store_id=? AND service_date=?",store,date);
        else execute(db,"INSERT INTO store_special_hours(store_id,service_date,is_closed,opens_at,closes_at) "
                +"VALUES(?,?,?,?,?) AS newer ON DUPLICATE KEY UPDATE is_closed=newer.is_closed,"
                +"opens_at=newer.opens_at,closes_at=newer.closes_at",store,date,"CLOSED".equals(hours.status),time(hours.opens),time(hours.closes));
        audit(db,store,actor,hours==null?"SPECIAL_DELETE":"SPECIAL_SAVE",
                Map.of("date",date.toString(),"hours",JSON.toJsonTree(before)),Map.of("date",date.toString(),"hours",JSON.toJsonTree(hours)));
    }

    private static void audit(Connection db,String store,String actor,String action,Object before,Object after) throws SQLException {
        String old=JSON.toJson(before), current=JSON.toJson(after);
        if(!old.equals(current)) execute(db,"INSERT INTO store_info_history(store_id,actor_member_id,action,before_value,after_value,changed_at) "
                +"VALUES(?,?,?,?,?,UTC_TIMESTAMP(6)+INTERVAL 9 HOUR)",store,actor,action,old,current);
    }

    private static LocalTime time(String value) { return value.isEmpty()?null:LocalTime.parse(value); }

    private static void execute(Connection db,String sql,Object... args) throws SQLException {
        try(PreparedStatement query=db.prepareStatement(sql)){
            for(int i=0;i<args.length;i++) query.setObject(i+1,args[i]);
            query.executeUpdate();
        }
    }
}
