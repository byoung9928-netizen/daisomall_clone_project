package daiso.product.controller;

import java.io.IOException;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Map;
import java.util.List;
import java.util.Set;
import java.util.LinkedHashMap;
import java.time.ZoneId;

import javax.naming.NamingException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;

import daiso.common.annotation.DaisoController;
import daiso.common.annotation.DaisoGetMapping;
import daiso.common.annotation.DaisoPostMapping;
import daiso.common.annotation.DaisoResponseBody;
import daiso.member.controller.MemberService;
import daiso.order.db.OrderDAO;
import daiso.product.dao.StoreInventoryDAO;
import daiso.product.dao.StoreInventoryDAO.HistoryFilter;
import daiso.product.dao.StoreManagerOperationsDAO;
import daiso.product.dao.StoreManagerDemoSalesDAO;
import daiso.product.dao.StoreManagerSettingsDAO.Profile;
import daiso.product.dao.StoreManagerOperationsDAO.PickupQuery;
import daiso.product.dao.StoreManagerOperationsDAO.PickupState;
import daiso.product.dao.StoreManagerOperationsDAO.Sale;

@DaisoController
public class StoreManagerController {
    private static final int PAGE_SIZE = 20;

    private static final String LOGIN = "redirect:/member/login";
    private static final String NO_ASSIGNMENT = "배정된 매장이 있는 관리자만 이용할 수 있습니다.";
    private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    @DaisoGetMapping("/store-manager/dashboard")
    public String dashboard(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return overview(request, response, "dashboard", "매장 대시보드", "store-manager/dashboard");
    }

    @DaisoGetMapping("/store-manager/assortment")
    public String assortment(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return StoreManagerAssortmentController.list(request, response);
    }

    @DaisoGetMapping("/store-manager/performance")
    public String performance(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return overview(request, response, "performance", "매장 성과 분석", "store-manager/performance");
    }

    @DaisoGetMapping("/store-manager/settings")
    public String settings(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return overview(request, response, "settings", "매장 정보 관리", "store-manager/settings");
    }

    private String overview(HttpServletRequest request, HttpServletResponse response,
            String section, String title, String view) throws IOException {
        response.setHeader("Cache-Control", "no-store");
        String memberId = StoreManagerAccess.memberId(request);
        if (memberId == null) {
            return LOGIN;
        }

        try (Connection connection = ProductQueries.connect()) {
            StoreManagerAccess manager = StoreManagerAccess.find(connection, memberId, false);
            if (manager == null) {
                connection.rollback();
                response.sendError(HttpServletResponse.SC_FORBIDDEN, NO_ASSIGNMENT);
                return null;
            }
            if ("dashboard".equals(section)) dashboardData(request, connection, manager);
            if ("performance".equals(section)) performanceData(request, connection, manager);
            if ("settings".equals(section)) {
                boolean enabled=StoreManagerSettingsController.DAO.available(connection);
                request.setAttribute("storeSettingsEnabled",enabled);
                request.setAttribute("storeProfile",enabled
                        ? StoreManagerSettingsController.DAO.read(connection,manager.storeId,true):new Profile());
                HttpSession session=request.getSession(false);
                if (manager.storeId.equals(session.getAttribute(StoreManagerSettingsController.NOTICE))) {
                    session.removeAttribute(StoreManagerSettingsController.NOTICE);
                    request.setAttribute("storeSettingsSaved",Boolean.TRUE);
                }
                request.setAttribute("storeManagerCsrf",AdminProductController.token(session));
                java.sql.PreparedStatement query = connection.prepareStatement("SELECT city FROM store_locations WHERE store_id=?");
                try (java.sql.PreparedStatement location = query) {
                    location.setString(1, manager.storeId);
                    try (java.sql.ResultSet row = location.executeQuery()) {
                        if (row.next()) request.setAttribute("storeManagerCity", row.getString(1));
                    }
                }
            }
            connection.commit();
            showManager(request, manager, section);
            request.setAttribute("storeManagerTitle", title);
            if ("dashboard".equals(section)) {
                request.setAttribute("storeManagerCheckedAt", OffsetDateTime.now(SEOUL).withNano(0));
            }
            return view;
        } catch (IllegalArgumentException error) {
            response.sendError(400, "조회 기간 또는 검색 조건을 확인해 주세요.");
            return null;
        } catch (SQLException | NamingException error) {
            request.getServletContext().log("매장 관리자 정보 조회 실패", error);
            response.sendError(HttpServletResponse.SC_SERVICE_UNAVAILABLE, "매장 관리자 화면을 불러오지 못했습니다.");
            return null;
        }
    }

    static void showManager(HttpServletRequest request, StoreManagerAccess manager, String section) {
        request.setAttribute("storeManagerName", manager.storeName);
        request.setAttribute("storeManagerId", manager.storeId);
        request.setAttribute("storeManagerLoginId", manager.loginId);
        request.setAttribute("storeManagerSection", section);
    }

    @DaisoGetMapping("/store-manager/inventory")
    public String inventory(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return "history".equals(request.getParameter("mode"))
                ? history(request, response, true, false) : StoreManagerInventoryController.list(request, response);
    }

    @DaisoGetMapping("/store-manager/history")
    public String history(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return history(request, response, false, false);
    }

    @DaisoGetMapping("/store-manager/history/csv")
    public String historyCsv(HttpServletRequest request, HttpServletResponse response) throws IOException {
        return history(request, response, false, true);
    }

    private String history(HttpServletRequest request, HttpServletResponse response, boolean legacy, boolean csv) throws IOException {
        response.setHeader("Cache-Control", "no-store");
        String memberId = StoreManagerAccess.memberId(request);
        if (memberId == null) return LOGIN;

        try (Connection connection = ProductQueries.connect()) {
            StoreManagerAccess manager = StoreManagerAccess.find(connection, memberId, false);
            if (manager == null) {
                response.sendError(403, NO_ASSIGNMENT);
                return null;
            }

            StoreManagerPeriod period = new StoreManagerPeriod(request);
            String product = ProductQueries.text(request, "product", 100);
            String keyword = ProductQueries.text(request, "q", 120);
            String type = ProductQueries.text(request, "historyType", 14);
            String actor = ProductQueries.text(request, "actor", 100);
            boolean oldest = "oldest".equals(request.getParameter("sort"));
            if (!StoreInventoryDAO.HistoryFilter.TYPES.contains(type)) throw new IllegalArgumentException();
            HistoryFilter filter = new HistoryFilter(period.start(), period.end(), type, actor, "", oldest, product);
            StoreInventoryDAO dao = StoreInventoryDAO.forInventory(connection);

            if (csv) {
                response.setContentType("text/csv; charset=UTF-8");
                response.setHeader("Content-Disposition", "attachment; filename=store-history.csv");
                response.setHeader("X-Content-Type-Options", "nosniff");
                StringBuilder content = new StringBuilder("\ufeff");
                AdminProductController.csvRow(content, "변경 시각", "상품 ID", "품번", "상품명", "유형", "변경 전", "변경 후",
                        "부족 기준 전", "부족 기준 후", "처리자", "사유", "주문번호");
                int batch = 500;
                for (int offset = 0; ; offset += batch) {
                    List<StoreInventoryDAO.History> rows = dao.history(connection, manager.storeId, keyword, filter, batch, offset);
                    for (StoreInventoryDAO.History row : rows) {
                        AdminProductController.csvRow(content, row.date, row.reference, row.code, row.name, row.type,
                                row.before, row.after, row.beforeThreshold, row.afterThreshold, row.actorLabel(), row.reason, row.orderNo);
                    }
                    if (rows.size() < batch) break;
                }
                connection.commit();
                response.getWriter().write(content.toString());
                response.flushBuffer();
                return null;
            }

            StoreInventoryDAO.HistoryStatistics stats = dao.historyStatistics(connection, manager.storeId, keyword, filter, period.hourly());
            int page = page(request, stats.total.count);
            Map<String, String> params = new LinkedHashMap<>();
            addPeriod(params, period);
            params.put("product", product);
            params.put("q", keyword);
            params.put("historyType", type);
            params.put("actor", actor);
            params.put("sort", oldest ? "oldest" : "");
            showManager(request, manager, "history");
            request.setAttribute("managerPeriod", period);
            request.setAttribute("historyFilters", params);
            request.setAttribute("historyStats", stats);
            request.setAttribute("historyCsv", ProductView.url(request.getContextPath(), "/app/store-manager/history/csv", params));
            request.setAttribute("storeManagerHistory", dao.history(connection, manager.storeId, keyword, filter,
                    PAGE_SIZE, (page - 1) * PAGE_SIZE));
            request.setAttribute("storeManagerHistoryPagination", pagination(request, "history", page, stats.total.count, params));
            connection.commit();
            return "store-manager/history";
        } catch (IllegalArgumentException error) {
            response.sendError(400, "이력 조회 조건을 확인해 주세요.");
        } catch (SQLException | NamingException error) {
            request.getServletContext().log("매장 관리자 재고 이력 조회 실패", error);
            response.sendError(503, "재고 이력을 불러오지 못했습니다.");
        }
        return null;
    }


    @DaisoGetMapping("/store-manager/pickup-orders")
    public String pickupOrders(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        response.setHeader("Cache-Control", "no-store");
        HttpSession session = request.getSession(false);
        String memberId = StoreManagerAccess.memberId(session);

        if (memberId == null) {
            return LOGIN;
        }

        try (Connection connection = ProductQueries.connect()) {
            StoreManagerAccess manager = StoreManagerAccess.find(connection, memberId, false);
            if (manager == null) {
                connection.rollback();
                response.sendError(HttpServletResponse.SC_FORBIDDEN, NO_ASSIGNMENT);
                return null;
            }
            String storeId = manager.storeId;

            showManager(request, manager, "pickup-orders");
            request.setAttribute("storeManagerCsrf", AdminProductController.token(session));
            PickupFilters filters = new PickupFilters(request);
            long total = OPERATIONS.countPickups(connection, storeId, filters.query);
            int page = page(request, total);
            request.setAttribute("pickupOrders", OPERATIONS.pickups(connection, storeId, filters.query,
                    PAGE_SIZE, (page - 1) * PAGE_SIZE));
            request.setAttribute("pickupTotals", OPERATIONS.pickupTotals(connection, storeId, LocalDate.now(SEOUL).atStartOfDay()));
            request.setAttribute("pickupFilters", filters.params());
            request.setAttribute("managerPeriod", filters.period);
            request.setAttribute("pickupTotal", total);
            request.setAttribute("pickupPagination", pagination(request, "pickup-orders", page, total, filters.params()));

            connection.commit();
            return "store-manager/pickup-orders";
        } catch (IllegalArgumentException error) {
            response.sendError(400, "픽업 조회 조건을 확인해 주세요.");
            return null;
        } catch (SQLException | NamingException | IllegalStateException error) {
            request.getServletContext().log("매장 픽업 주문 조회 실패", error);
            response.sendError(503, "픽업 주문을 불러오지 못했습니다.");
            return null;
        }
    }

    private static final StoreManagerOperationsDAO OPERATIONS = new StoreManagerOperationsDAO();
    private static final StoreManagerDemoSalesDAO DEMO_SALES = new StoreManagerDemoSalesDAO();

    private static final class PickupFilters {
        final PickupState state;
        final String keyword;
        final boolean oldest, closedToday, completedToday;
        final StoreManagerPeriod period;
        final PickupQuery query;

        PickupFilters(HttpServletRequest request) {
            String value = ProductQueries.text(request, "state", 16);
            state = value.isEmpty() ? PickupState.ALL : PickupState.valueOf(value);
            keyword = ProductQueries.text(request, "q", 120);
            oldest = "oldest".equals(request.getParameter("sort"));
            closedToday = state == PickupState.CLOSED && "1".equals(request.getParameter("closedToday"));
            completedToday=state==PickupState.PICKED_UP && "1".equals(request.getParameter("completedToday"));
            period = closedToday || completedToday || ProductQueries.text(request, "period", 8).isEmpty()
                    ? null : new StoreManagerPeriod(request);
            LocalDateTime today = LocalDate.now(SEOUL).atStartOfDay();
            query = new PickupQuery(state, closedToday || completedToday ? today : period == null ? null : period.start(),
                    closedToday || completedToday ? today.plusDays(1) : period == null ? null : period.end(),
                    keyword, oldest, closedToday, completedToday);
        }

        Map<String, String> params() {
            Map<String, String> params = new LinkedHashMap<>();
            params.put("state", state.name());
            params.put("q", keyword);
            params.put("sort", oldest ? "oldest" : "");
            params.put("closedToday", closedToday ? "1" : "");
            params.put("completedToday", completedToday ? "1" : "");
            if (period != null) addPeriod(params, period);
            return params;
        }
    }

    private static void addPeriod(Map<String, String> params, StoreManagerPeriod period) {
        params.put("period", period.preset);
        params.put("start", period.first.toString());
        params.put("end", period.last.toString());
    }

    private static int page(HttpServletRequest request, long total) {
        return Math.min(pages(total), ProductQueries.integer(request, "page", 1, 1, Integer.MAX_VALUE / PAGE_SIZE));
    }

    private static int pages(long total) {
        return Math.toIntExact(Math.max(1, (total + PAGE_SIZE - 1) / PAGE_SIZE));
    }

    private static InventoryPagination pagination(HttpServletRequest request, String section, int page, long total,
            Map<String, String> params) {
        return new InventoryPagination(page, pages(total), target -> ProductView.url(request.getContextPath(),
                "/app/store-manager/" + section, ProductView.with(params, "page", Integer.toString(target))));
    }

    private static void dashboardData(HttpServletRequest request, Connection connection, StoreManagerAccess manager)
            throws SQLException {
        LocalDateTime today = LocalDate.now(SEOUL).atStartOfDay();
        StoreInventoryDAO inventory = StoreInventoryDAO.forInventory(connection);
        request.setAttribute("stockSummary", inventory.summary(connection, manager.storeId));
        request.setAttribute("pickupTotals", OPERATIONS.pickupTotals(connection, manager.storeId, today));
        request.setAttribute("recentPickups", OPERATIONS.pickups(connection, manager.storeId,
                new PickupQuery(PickupState.WAITING, null, null, "", false, false), 5, 0));
        request.setAttribute("stockAttention", stockAttention(connection, manager.storeId, inventory));
        request.setAttribute("recentHistory", inventory.history(connection, manager.storeId, "",
                new HistoryFilter(null, null, "", "", "", false), 5, 0));
    }

    private static List<StoreInventoryDAO.InventorySnapshot> stockAttention(Connection connection, String store,
            StoreInventoryDAO inventory) throws SQLException {
        List<StoreInventoryDAO.InventorySnapshot> result = new java.util.ArrayList<>();
        for (StoreInventoryDAO.State state : List.of(StoreInventoryDAO.State.SOLD_OUT, StoreInventoryDAO.State.LOW)) {
            if (result.size() == 5) break;
            result.addAll(inventory.inventorySnapshots(connection, new StoreInventoryDAO.InventoryFilter(
                    store, "", "", "", state), StoreInventoryDAO.ManagerSort.QUANTITY, 5 - result.size(), 0));
        }
        return result;
    }

    private static void performanceData(HttpServletRequest request, Connection connection, StoreManagerAccess manager)
            throws SQLException {
        StoreManagerPeriod period = new StoreManagerPeriod(request);
        String tab = ProductQueries.text(request, "tab", 14);
        if (tab.isEmpty()) tab = "overview";
        if (!Set.of("overview", "products", "pickup", "inventory").contains(tab)) throw new IllegalArgumentException();
        request.setAttribute("performanceTab", tab);
        request.setAttribute("managerPeriod", period);
        LocalDateTime start = period.start(), end = period.end();
        String store = manager.storeId;
        boolean demoEnabled=DEMO_SALES.available(connection);
        boolean demo=demoEnabled && "1".equals(request.getParameter("demo"));
        request.setAttribute("demoEnabled",demoEnabled);
        request.setAttribute("demoIncluded",demo);
        switch (tab) {
            case "overview":
                LocalDateTime now=LocalDateTime.now(SEOUL);
                boolean today=period.hourly() && start.toLocalDate().equals(now.toLocalDate());
                LocalDateTime currentEnd=today?now:end;
                LocalDateTime previousEnd=today?now.minusDays(1):start;
                request.setAttribute("salesTrend", OPERATIONS.salesTrend(connection, store, start, currentEnd, period.hourly()));
                request.setAttribute("previousSales", OPERATIONS.salesTrend(connection, store, period.previousStart(), previousEnd, period.hourly()));
                request.setAttribute("observedSalesEnd",currentEnd);
                request.setAttribute("pickupUnitTrend",OPERATIONS.salesActivity(connection,store,start,currentEnd,period.hourly(),false));
                request.setAttribute("pickupRefundTrend",OPERATIONS.salesActivity(connection,store,start,currentEnd,period.hourly(),true));
                if(demo){
                    request.setAttribute("demoUnitTrend",DEMO_SALES.activity(connection,store,start,currentEnd,period.hourly(),false));
                    request.setAttribute("demoRefundTrend",DEMO_SALES.activity(connection,store,start,currentEnd,period.hourly(),true));
                    request.setAttribute("demoTotals",DEMO_SALES.totals(connection,store,start,currentEnd));
                    request.setAttribute("previousDemoTotals",DEMO_SALES.totals(connection,store,period.previousStart(),previousEnd));
                    request.setAttribute("demoTrend",DEMO_SALES.trend(connection,store,start,currentEnd,period.hourly()));
                }
                request.setAttribute("salesProducts", OPERATIONS.saleCategories(connection, store, start, end));
                request.setAttribute("completedRefundTotal", OPERATIONS.completedRefundTotal(connection, store, start, currentEnd));
                break;
            case "products":
                String q = ProductQueries.text(request, "q", 120);
                boolean quantity = "units".equals(request.getParameter("rank"));
                int page = ProductQueries.integer(request, "page", 1, 1, Integer.MAX_VALUE / PAGE_SIZE);
                String category=ProductQueries.text(request,"category",100);
                int top="10".equals(request.getParameter("top"))?10:5;
                String exact=ProductQueries.text(request,"selectedProductId",100);
                List<StoreManagerDemoSalesDAO.Product> products=DEMO_SALES.products(connection,store,start,end,demo,
                        q,category,exact,quantity,PAGE_SIZE+1,(page-1)*PAGE_SIZE);
                Map<String, String> filters = new LinkedHashMap<>();
                addPeriod(filters, period);
                filters.put("tab", tab);
                filters.put("q", q);
                filters.put("rank", quantity ? "units" : "");
                filters.put("demo",demo?"1":"");
                filters.put("top",Integer.toString(top));
                filters.put("category",category);
                filters.put("selectedProductId",exact);
                request.setAttribute("salesProducts", products.subList(0, Math.min(PAGE_SIZE, products.size())));
                request.setAttribute("bestSellers", DEMO_SALES.products(connection,store,start,end,demo,"",category,"",quantity,top,0));
                request.setAttribute("saleCategories",DEMO_SALES.categories(connection,store,start,end,demo));
                request.setAttribute("salesPrevious", page > 1 ? ProductView.url(request.getContextPath(), "/app/store-manager/performance",
                        ProductView.with(filters, "page", Integer.toString(page - 1))) : null);
                request.setAttribute("salesNext", products.size() > PAGE_SIZE ? ProductView.url(request.getContextPath(), "/app/store-manager/performance",
                        ProductView.with(filters, "page", Integer.toString(page + 1))) : null);
                break;
            case "pickup":
                request.setAttribute("performance", OPERATIONS.performance(connection, store, start, end));
                request.setAttribute("periodCompleted",OPERATIONS.pickupCompleted(connection,store,start,end));
                request.setAttribute("pickupDurations",OPERATIONS.pickupDurations(connection,store,start,end));
                request.setAttribute("orderTrend", OPERATIONS.orderTrend(connection, store, start, end, period.hourly()?"hour":"day"));
                request.setAttribute("orderHours", OPERATIONS.orderTrend(connection, store, start, end, "hour"));
                request.setAttribute("orderWeekdays", OPERATIONS.orderTrend(connection, store, start, end, "weekday"));
                break;
            default:
                StoreInventoryDAO inventory = StoreInventoryDAO.forInventory(connection);
                request.setAttribute("stockSummary", inventory.summary(connection, store));
                request.setAttribute("stockAttention", stockAttention(connection, store, inventory));
                request.setAttribute("stockCategories", OPERATIONS.inventoryCategories(connection, store));
                request.setAttribute("outOfStockSales", OPERATIONS.saleProducts(connection, store, start, end, "", true, true, 5, 0));
                request.setAttribute("noSales", OPERATIONS.noSales(connection, store, start, end));
                request.setAttribute("receivedStock", inventory.historyStatistics(connection, store, "",
                        new HistoryFilter(start, end, "RECEIVE", "", "", false), false).total.increase);
                request.setAttribute("damagedStock", inventory.historyStatistics(connection, store, "",
                        new HistoryFilter(start, end, "DAMAGE", "", "", false), false).total.decrease);
        }
    }


    @DaisoGetMapping("/store-manager/performance/suggestions")
    @DaisoResponseBody
    public String performanceSuggestions(HttpServletRequest request,HttpServletResponse response) throws IOException {
        response.setHeader("Cache-Control","no-store");
        try(Connection db=ProductQueries.connect()){
            StoreManagerAccess manager=StoreManagerAccess.find(db,StoreManagerAccess.memberId(request),false);
            if(manager==null){response.setStatus(403);return "[]";}
            String keyword=ProductQueries.text(request,"q",120);
            if(keyword.isBlank()) return "[]";
            StoreManagerPeriod period=new StoreManagerPeriod(request);
            boolean demo="1".equals(request.getParameter("demo"))&&DEMO_SALES.available(db);
            String category=ProductQueries.text(request,"category",100);
            com.google.gson.JsonArray items=new com.google.gson.JsonArray();
            for(StoreManagerDemoSalesDAO.Product product:DEMO_SALES.products(db,manager.storeId,period.start(),period.end(),
                    demo,keyword,category,"","units".equals(request.getParameter("rank")),10,0)){
                AdminProductSuggestions.add(items,request.getContextPath(),product.id,product.name,
                        product.code==null?"":product.code,product.image,product.price,product.stock,
                        product.carried==null?"미취급":product.carried?"취급 중":"취급 종료");
            }
            db.commit();
            return items.toString();
        }catch(IllegalArgumentException error){response.setStatus(400);}
        catch(SQLException | NamingException error){
            request.getServletContext().log("판매 상품 자동완성 조회 실패",error);
            response.setStatus(503);
        }
        return "[]";
    }

    @DaisoGetMapping("/store-manager/performance/product-trend")
    @DaisoResponseBody
    public String productTrend(HttpServletRequest request,HttpServletResponse response) throws IOException {
        response.setHeader("Cache-Control","no-store");
        try(Connection db=ProductQueries.connect()){
            StoreManagerAccess manager=StoreManagerAccess.find(db,StoreManagerAccess.memberId(request),false);
            if(manager==null){response.setStatus(403);return "[]";}
            String product=ProductQueries.text(request,"product",100);
            if(product.isBlank()) throw new IllegalArgumentException();
            StoreManagerPeriod period=new StoreManagerPeriod(request);
            boolean demo="1".equals(request.getParameter("demo"))&&DEMO_SALES.available(db);
            List<StoreManagerOperationsDAO.Trend> values=DEMO_SALES.productTrend(db,manager.storeId,period.start(),period.end(),demo,product,period.hourly());
            db.commit();
            return new com.google.gson.Gson().toJson(values);
        }catch(IllegalArgumentException error){response.setStatus(400);}
        catch(SQLException | NamingException error){
            request.getServletContext().log("상품 판매 추이 조회 실패",error);
            response.setStatus(503);
        }
        return "[]";
    }

    // 스캔한 QR이 로그인한 관리자의 담당 매장 주문인지 조회한다.
    @DaisoPostMapping("/store-manager/pickup-orders/scan")
    @DaisoResponseBody
    public String scanPickupOrder(HttpServletRequest request,
            HttpServletResponse response) throws IOException {
        response.setHeader("Cache-Control", "no-store");

        HttpSession session = request.getSession(false);
        String memberId = StoreManagerAccess.memberId(session);

        if (memberId == null) {
            response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
            return "매장 관리자 계정으로 로그인해 주세요.";
        }

        if (!AdminProductController.validToken(request, session)) {
            response.setStatus(HttpServletResponse.SC_FORBIDDEN);
            return "픽업 주문 화면을 다시 열어 주세요.";
        }

        String pickupToken = request.getParameter("pickupToken");
        if (pickupToken == null || !pickupToken.matches("[A-Za-z0-9_-]{43}")) {
            response.setStatus(HttpServletResponse.SC_BAD_REQUEST);
            return "픽업 QR을 다시 스캔해 주세요.";
        }

        try (Connection connection = ProductQueries.connect()) {
            StoreManagerAccess manager = StoreManagerAccess.find(connection, memberId, false);
            if (manager == null) {
                connection.rollback();
                response.setStatus(HttpServletResponse.SC_FORBIDDEN);
                return NO_ASSIGNMENT;
            }

            String orderNo = new OrderDAO().findReadyPickupOrderNoByToken(
                    connection, manager.storeId, pickupToken);
            connection.commit();

            if (orderNo == null) {
                response.setStatus(HttpServletResponse.SC_NOT_FOUND);
                return "이 QR로 수령할 수 있는 주문을 찾지 못했습니다.";
            }

            return orderNo;
        } catch (SQLException | NamingException error) {
            request.getServletContext().log("픽업 QR 주문 조회 실패", error);
            response.setStatus(HttpServletResponse.SC_SERVICE_UNAVAILABLE);
            return "픽업 주문을 확인하지 못했습니다.";
        }
    }
    @DaisoPostMapping("/store-manager/pickup-orders/status")
    public String updatePickupStatus(HttpServletRequest request,
            HttpServletResponse response) throws IOException {
        HttpSession session = request.getSession(false);
        String memberId = StoreManagerAccess.memberId(session);
        if (memberId == null) {
            return LOGIN;
        }

        if (!AdminProductController.validToken(request, session)) {
            response.sendError(403, "픽업 주문 화면을 다시 열어 주세요.");
            return null;
        }

        String orderNo = request.getParameter("orderNo");
        String action = request.getParameter("action");
        if (orderNo == null || orderNo.isBlank() || orderNo.length() > 100
                || !("ready".equals(action) || "complete".equals(action))) {
            response.sendError(400, "주문번호와 처리 동작을 확인해 주세요.");
            return null;
        }

        try (Connection connection = ProductQueries.connect()) {
            StoreManagerAccess manager = StoreManagerAccess.findForWrite(connection, memberId);
            if (manager == null) {
                connection.rollback();
                response.sendError(HttpServletResponse.SC_FORBIDDEN, NO_ASSIGNMENT);
                return null;
            }
            String storeId = manager.storeId;

            boolean completing = "complete".equals(action);
            String pickupToken = null;
            if (completing) {
                pickupToken = request.getParameter("pickupToken");
                if (pickupToken == null || !pickupToken.matches("[A-Za-z0-9__-]{43}")) {
                    connection.rollback();
                    response.sendError(400, "픽업QR을 다시 스캔해 주세요.");
                    return null;
                }
                boolean passwordVerified;
                try {
                    passwordVerified = new MemberService().verifyStoreManagerPassword(
                            memberId, request.getParameter("approvalPassword"));
                } catch (Exception error) {
                    connection.rollback();
                    request.getServletContext().log("픽업 승인정보 확인 실패", error);
                    response.sendError(503, "승인 정보를 확인하지 못했습니다.");
                    return null;
                }
                if (!passwordVerified) {
                    connection.rollback();
                    response.sendError(403, "매장 관리자비밀번호가 올바르지 않습니다.");
                    return null;
                }
            }
            boolean changed = new OrderDAO().advancePickupStatus(
                    connection, storeId, orderNo, completing, pickupToken);
            if (!changed) {
                connection.rollback();
                response.sendError(409, "처리할 수 없는 주문입니다. 목록을 새로고침해 주세요.");
                return null;
            }

            connection.commit();
            return "redirect:/store-manager/pickup-orders";
        } catch (SQLException | NamingException error) {
            request.getServletContext().log("픽업 주문 상태 변경 실패", error);
            response.sendError(503, "픽업 주문 상태를 변경하지 못했습니다.");
            return null;
        }
    }
}
