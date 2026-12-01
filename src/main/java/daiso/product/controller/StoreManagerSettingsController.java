package daiso.product.controller;

import daiso.common.annotation.DaisoController;
import daiso.common.annotation.DaisoPostMapping;
import daiso.product.dao.StoreInventoryDAO;
import daiso.product.dao.StoreManagerSettingsDAO;
import daiso.product.dao.StoreManagerSettingsDAO.Hours;
import daiso.product.dao.StoreManagerSettingsDAO.Profile;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.Set;
import javax.naming.NamingException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;

@DaisoController
public final class StoreManagerSettingsController {
    static final StoreManagerSettingsDAO DAO=new StoreManagerSettingsDAO();
    static final String NOTICE=StoreManagerSettingsController.class.getName()+".notice";

    @DaisoPostMapping("/store-manager/settings/save")
    public String save(HttpServletRequest request,HttpServletResponse response) throws IOException {
        request.setCharacterEncoding(StandardCharsets.UTF_8.name());
        response.setHeader("Cache-Control","no-store");
        HttpSession session=request.getSession(false);
        String member=StoreManagerAccess.memberId(session);
        if (member==null || !AdminProductController.validToken(request,session)) {
            response.sendError(403,"관리자 권한과 화면을 다시 확인하세요.");
            return null;
        }
        try(Connection db=ProductQueries.connect()){
            try{
                StoreManagerAccess access=StoreManagerAccess.findForWrite(db,member);
                if(access==null || !new StoreInventoryDAO().lockStore(db,access.storeId,"")){
                    db.rollback();
                    response.sendError(403,"현재 매장 배정을 확인하세요.");
                    return null;
                }
                if(!DAO.available(db)){
                    db.rollback();
                    response.sendError(409,"매장 운영 정보 저장 구조가 준비되지 않았습니다.");
                    return null;
                }
                String action=field(request,"operation",20);
                switch(action){
                    case "PROFILE": DAO.save(db,access.storeId,member,profile(request)); break;
                    case "SPECIAL_SAVE":
                        Hours hours=hours(request,"special");
                        if(!hours.scheduled()) throw new IllegalArgumentException("예외 일정의 운영 상태를 선택하세요.");
                        DAO.special(db,access.storeId,member,date(request),hours);
                        break;
                    case "SPECIAL_DELETE": DAO.special(db,access.storeId,member,date(request),null); break;
                    default: throw new IllegalArgumentException("지원하지 않는 작업입니다.");
                }
                db.commit();
                session.setAttribute(NOTICE,access.storeId);
                return "redirect:/store-manager/settings";
            } catch(SQLException | RuntimeException error){
                try{db.rollback();}catch(SQLException rollback){error.addSuppressed(rollback);}
                throw error;
            }
        } catch(IllegalArgumentException error){
            response.sendError(400,error.getMessage());
        } catch(SQLException | NamingException error){
            request.getServletContext().log("매장 운영 정보 저장 실패",error);
            response.sendError(503,"매장 운영 정보를 저장하지 못했습니다.");
        }
        return null;
    }

    private static Profile profile(HttpServletRequest request){
        Profile value=new Profile();
        value.phone=field(request,"phone",30);
        if(!value.phone.matches("[0-9+() .-]*")) throw new IllegalArgumentException("전화번호 형식이 올바르지 않습니다.");
        value.announcement=field(request,"announcement",500);
        value.pickupNote=field(request,"pickupNote",500);
        value.customerNote=field(request,"customerNote",500);
        for(int weekday=1;weekday<=7;weekday++){
            Hours hours=hours(request,"day"+weekday);
            if(hours.scheduled()) value.weekly.put(weekday,hours);
        }
        for(String facility:StoreManagerSettingsDAO.FACILITIES){
            String status=field(request,facility,7);
            if(!Set.of("UNKNOWN","YES","NO").contains(status)) throw new IllegalArgumentException("편의시설 상태를 확인하세요.");
            if(!"UNKNOWN".equals(status)) value.facilities.put(facility,status);
        }
        return value;
    }

    private static Hours hours(HttpServletRequest r,String name) {
        return new Hours(field(r,name+"State",7),field(r,name+"Open",5),field(r,name+"Close",5));
    }

    private static LocalDate date(HttpServletRequest request){
        String value=field(request,"specialDate",10);
        try{
            if(!value.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}")) throw new DateTimeParseException("",value,0);
            LocalDate date=LocalDate.parse(value);
            if(date.getYear()<1900) throw new DateTimeParseException("",value,0);
            return date;
        }catch(DateTimeParseException error){throw new IllegalArgumentException("예외 적용 날짜를 확인하세요.");}
    }

    private static String field(HttpServletRequest request,String key,int max) {
        String value=request.getParameter(key);
        if(value==null) return "";
        value=value.strip();
        if(value.length()>max) throw new IllegalArgumentException("입력 길이가 허용 범위를 넘었습니다.");
        return value;
    }
}
