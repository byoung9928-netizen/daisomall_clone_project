<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="java.text.NumberFormat,java.util.Locale,java.util.List,java.util.Map" %>
<%@ page import="daiso.product.dao.StoreManagerOperationsDAO.Trend,daiso.product.dao.StoreManagerOperationsDAO.Sale,daiso.product.dao.StoreManagerOperationsDAO.Performance,daiso.product.dao.StoreInventoryDAO.Summary" %>
<%!
    private String ratio(long count, long total) {
        return total == 0 ? "집계 없음" : String.format(Locale.KOREA, "%.1f%%", count * 100.0 / total);
    }
%>
<%
    String tab=(String)request.getAttribute("performanceTab");
    NumberFormat nf=NumberFormat.getIntegerInstance(Locale.KOREA);
    Performance result=(Performance)request.getAttribute("performance");
%>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %></head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations store-manager-inventory" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">매장 성과 분석</h1>
        <form class="admin-search store-inventory-filters" method="get" action="<%= storeManagerBase %>performance">
            <%@ include file="period-fields.jspf" %>
            <input type="hidden" name="tab" value="<%= tab %>">
            <% if("products".equals(tab)){ %>
                <label class="field store-search-main">상품 검색<input name="q" maxlength="120" value="<%= ProductView.escape(request.getParameter("q")) %>" placeholder="상품명·품번·상품 ID"></label>
                <label class="field">순위 기준<select name="rank"><option value="">상품 매출</option><option value="units" <%= "units".equals(request.getParameter("rank")) ? "selected" : "" %>>판매량</option></select></label>
            <% } %>
            <div class="store-search-actions"><button class="button primary">조회</button></div>
        </form>
        <nav class="ops-tabs" aria-label="매장 성과 분석 메뉴">
            <% for(String[] item:new String[][]{{"overview","종합 성과"},{"products","상품 판매 분석"},{"pickup","픽업 운영 분석"},{"inventory","재고 운영 분석"}}){ %>
                <a class="button secondary" href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/performance",
                        Map.of("tab",item[0],"period",managerPeriod.preset,"start",managerPeriod.first.toString(),"end",managerPeriod.last.toString())) %>"
                    <%= item[0].equals(tab) ? "aria-current=\"page\"" : "" %>><%= item[1] %></a>
            <% } %>
        </nav>

        <% if("overview".equals(tab)){
            List<Trend> sales=(List<Trend>)request.getAttribute("salesTrend");
            List<Trend> previous=(List<Trend>)request.getAttribute("previousSales");
            List<Trend> categories=(List<Trend>)request.getAttribute("salesProducts");
            long gross=sales.stream().mapToLong(item->item.total).sum();
            long net=sales.stream().mapToLong(item->item.secondary).sum();
            long previousNet=previous.stream().mapToLong(item->item.secondary).sum();
            long units=categories.stream().mapToLong(item->item.secondary).sum();
            long max=sales.stream().mapToLong(item->item.total).max().orElse(0);
        %>
            <p class="ops-muted">결제 승인일 기준 상품 금액입니다. 취소·환불 완료 주문은 순매출·판매량에서 제외합니다. 픽업 수수료·포인트는 상품 매출에 포함하지 않습니다.</p>
            <div class="admin-stats store-inventory-cards">
                <% String[] labels={"총 상품 매출","순상품 매출","순판매 수량","픽업 순상품 매출","오프라인 시연 매출","완료 환불 금액"};
                   String[] values={nf.format(gross)+"원",nf.format(net)+"원",nf.format(units)+"개",nf.format(net)+"원","데이터 없음",nf.format(request.getAttribute("completedRefundTotal"))+"원"};
                   for(int n=0;n<labels.length;n++){ %>
                    <div class="admin-stat"><span class="store-card-label"><%= labels[n] %></span><span class="store-card-value"><strong><%= values[n] %></strong></span></div>
                <% } %>
            </div>
            <div class="ops-grid">
                <section class="admin-panel ops-panel">
                    <h2><%= managerPeriod.hourly() ? "시간별" : "일별" %> 픽업 상품 매출</h2>
                    <p class="ops-muted">회색 막대는 총매출, 빨간 막대는 순매출입니다. 기록이 있는 구간을 표시합니다.</p>
                    <% if(sales.isEmpty()){ %><p>기간 내 결제 승인 기록이 없습니다.</p><% } %>
                    <ul class="ops-bars">
                    <% for(Trend item:sales){ %><li><span><%= ProductView.escape(item.label) %></span><div>
                        <meter class="ops-neutral" max="<%= Math.max(1,max) %>" value="<%= item.total %>" aria-label="총매출"></meter>
                        <meter max="<%= Math.max(1,max) %>" value="<%= item.secondary %>" aria-label="순매출"></meter>
                    </div><strong><%= nf.format(item.total) %> / <%= nf.format(item.secondary) %>원</strong></li><% } %>
                    </ul>
                </section>
                <section class="admin-panel ops-panel">
                    <h2>이전 기간 및 채널 비교</h2>
                    <dl class="ops-values">
                        <dt>직전 동일 일수 순매출</dt><dd><%= nf.format(previousNet) %>원</dd>
                        <dt>순매출 증감</dt><dd><%= net>previousNet ? "+" : "" %><%= nf.format(net-previousNet) %>원</dd>
                        <dt>순매출에서 제외한 상품 금액</dt><dd><%= nf.format(gross-net) %>원</dd>
                        <dt>픽업 비중 (집계 채널)</dt><dd><%= ratio(net,net) %></dd>
                        <dt>오프라인 시연 판매</dt><dd>포함하지 않음</dd>
                    </dl>
                    <p class="ops-muted">총매출과 순매출의 차이는 승인일 기준 취소·환불 주문의 상품 금액입니다. 완료 환불 금액은 선택 기간에 실제 환불이 처리된 결제 금액이므로 집계 시점과 금액 범위가 다릅니다.</p>
                </section>
            </div>
        <% } else if("products".equals(tab)){
            List<Sale> sales=(List<Sale>)request.getAttribute("salesProducts");
            List<Sale> leaders=(List<Sale>)request.getAttribute("bestSellers");
            List<Trend> categories=(List<Trend>)request.getAttribute("saleCategories");
            long sum=categories.stream().mapToLong(item->item.total).sum();
            String[] colors={"#b80024","#ff8f6f","#cc5e8c","#6558c4","#52a293","#b99454"};
            StringBuilder slices=new StringBuilder();
            long cumulative=0;
            for(int i=0;i<categories.size() && sum>0;i++){
                if(i>0) slices.append(',');
                long amount=categories.get(i).total;
                slices.append(colors[i%colors.length]).append(' ').append(cumulative*100.0/sum).append("% ");
                cumulative+=amount;
                slices.append(cumulative*100.0/sum).append('%');
            }
        %>
            <div class="ops-grid">
                <section class="admin-panel ops-panel"><h2>인기 상품 TOP 5</h2>
                    <% if(leaders.isEmpty()){ %><p class="ops-muted">기간 내 판매 상품이 없습니다.</p><% } %>
                    <ol class="ops-ranking">
                    <% for(Sale sell:leaders){ %><li><strong><%= ProductView.escape(sell.name) %></strong>
                        <small><%= nf.format(sell.units) %>개 · <%= nf.format(sell.revenue) %>원</small></li><% } %>
                    </ol>
                </section>
                <section class="admin-panel ops-panel"><h2>대분류별 상품 매출</h2>
                    <% if(sum>0){ %><div class="ops-donut" aria-hidden="true" style="--donut:conic-gradient(<%= slices.toString() %>)"><strong><%= nf.format(sum) %>원</strong></div><% } %>
                    <% if(categories.isEmpty()){ %><p class="ops-muted">집계할 상품 매출이 없습니다.</p><% } %>
                    <dl class="ops-values">
                    <% for(Trend item:categories){ %><dt><%= ProductView.escape(item.label) %></dt><dd><%= nf.format(item.total) %>원 · <%= ratio(item.total,sum) %></dd><% } %>
                    </dl>
                </section>
            </div>
            <section class="admin-panel ops-panel">
                <h2>상품별 판매 내역</h2>
                <div class="admin-table-scroll ops-table"><table class="admin-table">
                    <thead><tr><th>상품명 · 품번</th><th>카테고리</th><th>판매량</th><th>상품 매출</th><th>상세</th></tr></thead>
                    <tbody>
                    <% if(sales.isEmpty()){ %><tr><td colspan="5">조건에 맞는 판매 상품이 없습니다.</td></tr><% }
                       int index=0;
                       for(Sale sell:sales){ index++; %>
                        <tr><td><strong><%= ProductView.escape(sell.name) %></strong><small><%= ProductView.escape(sell.code) %></small></td>
                            <td><%= ProductView.escape(sell.category) %></td><td><%= nf.format(sell.units) %>개</td><td><%= nf.format(sell.revenue) %>원</td>
                            <td><button type="button" class="button secondary" data-ops-open="sale-<%= index %>">상세 분석</button></td></tr>
                    <% } %>
                    </tbody>
                </table></div>
                <nav class="store-manager-quick-links ops-pages" aria-label="상품 판매 페이지">
                    <% if(request.getAttribute("salesPrevious")!=null){ %><a class="button secondary" href="<%= request.getAttribute("salesPrevious") %>">이전</a><% } %>
                    <% if(request.getAttribute("salesNext")!=null){ %><a class="button secondary" href="<%= request.getAttribute("salesNext") %>">다음</a><% } %>
                </nav>
                <% index=0;for(Sale sell:sales){index++; %>
                    <dialog class="store-inventory-dialog ops-dialog" id="sale-<%= index %>" aria-label="상품 상세 분석">
                        <form method="dialog">
                            <header class="store-inventory-dialog-header"><h2>상품 상세 분석</h2><button class="button secondary">닫기</button></header>
                            <div class="store-dialog-content">
                                <h3><%= ProductView.escape(sell.name) %></h3>
                                <dl class="ops-values">
                                    <dt>상품 ID · 품번</dt><dd><%= ProductView.escape(sell.id) %> · <%= ProductView.escape(sell.code) %></dd>
                                    <dt>판매량</dt><dd><%= nf.format(sell.units) %>개</dd>
                                    <dt>상품 매출</dt><dd><%= nf.format(sell.revenue) %>원</dd>
                                    <dt>현재 매장 재고</dt><dd><%= sell.stock==null ? "해당 없음" : nf.format(sell.stock)+"개" %></dd>
                                </dl>
                                <a class="button secondary" href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/inventory",Map.of("selectedProductId",sell.id)) %>">매장 재고 보기</a>
                            </div>
                        </form>
                    </dialog>
                <% } %>
            </section>
        <% } else if("pickup".equals(tab)){ %>
            <p class="ops-muted">선택 기간에 접수된 픽업 주문의 현재 상태를 기준으로 집계합니다.</p>
            <div class="admin-stats store-inventory-cards">
                <% String[] titles={"픽업 주문","수령 완료율","취소율","환불율","평균 승인 주문 금액"};
                   String[] content={nf.format(result.orders)+"건",ratio(result.pickedUp,result.orders),ratio(result.cancelled,result.orders),
                           ratio(result.refunded,result.orders),result.averageOrder==null ? "승인 기록 없음" : nf.format(result.averageOrder)+"원"};
                   for(int n=0;n<titles.length;n++){ %>
                    <div class="admin-stat"><span class="store-card-label"><%= titles[n] %></span><span class="store-card-value"><strong><%= content[n] %></strong></span></div>
                <% } %>
            </div>
            <p class="ops-muted">준비·수령 완료 시각이 수집되지 않아 소요 시간을 계산할 수 없습니다.</p>
            <div class="ops-grid">
                <% String[] days={"월","화","수","목","금","토","일"};
                   for(String[] chart:new String[][]{{"orderTrend","날짜별 주문 추이"},{"orderHours","시간대별 주문"},{"orderWeekdays","요일별 주문"}}){
                       List<Trend> series=(List<Trend>)request.getAttribute(chart[0]);
                       long max=series.stream().mapToLong(item->item.total).max().orElse(0); %>
                    <section class="admin-panel ops-panel"><h2><%= chart[1] %></h2>
                        <% if(series.isEmpty()){ %><p>기록된 주문이 없습니다.</p><% } %>
                        <ul class="ops-bars">
                        <% for(Trend item:series){ String key="orderWeekdays".equals(chart[0]) ? days[Integer.parseInt(item.label)]+"요일" : item.label; %>
                            <li><span><%= ProductView.escape(key) %></span><meter max="<%= Math.max(1,max) %>" value="<%= item.total %>" aria-label="<%= ProductView.escape(key) %> 주문"></meter><strong><%= nf.format(item.total) %>건</strong></li>
                        <% } %>
                        </ul>
                    </section>
                <% } %>
            </div>
        <% } else {
            Summary stock=(Summary)request.getAttribute("stockSummary");
            List<Sale> unavailable=(List<Sale>)request.getAttribute("outOfStockSales");
            List<Trend> stockCategories=(List<Trend>)request.getAttribute("stockCategories");
            List<Trend> idle=(List<Trend>)request.getAttribute("noSales");
        %>
            <p class="ops-muted">정상·부족·품절은 현재 재고입니다. 입고·파손과 상품 판매는 선택 기간을 기준으로 표시합니다.</p>
            <div class="admin-stats store-inventory-cards">
                <% String[] titles={"정상 재고","재고 부족","품절","입고","파손"};
                   long[] totals={stock.kinds-stock.low-stock.soldOut,stock.low,stock.soldOut,
                           (Long)request.getAttribute("receivedStock"),(Long)request.getAttribute("damagedStock")};
                   for(int n=0;n<titles.length;n++){ %>
                    <div class="admin-stat"><span class="store-card-label"><%= titles[n] %></span><span class="store-card-value"><strong><%= nf.format(totals[n]) %></strong><span><%= n<3 ? "종" : "개" %></span></span></div>
                <% } %>
            </div>
            <div class="ops-grid">
                <section class="admin-panel ops-panel"><h2>재고 관리 필요 상품</h2><%@ include file="attention-table.jspf" %></section>
                <section class="admin-panel ops-panel"><h2>판매 상품 중 품절</h2>
                    <% if(unavailable.isEmpty()){ %><p class="ops-muted">품절된 판매 상품이 없습니다.</p><% } %>
                    <ul class="ops-ranking"><% for(Sale item:unavailable){ %><li><%= ProductView.escape(item.name) %><small>선택 기간 판매 <%= nf.format(item.units) %>개</small></li><% } %></ul>
                </section>
                <section class="admin-panel ops-panel"><h2>선택 기간 미판매 상품</h2>
                    <% if(idle.isEmpty()){ %><p class="ops-muted">해당 상품이 없습니다.</p><% } %>
                    <ul class="ops-ranking"><% for(Trend item:idle){ %><li><%= ProductView.escape(item.label) %><small>현재 <%= nf.format(item.total) %>개</small></li><% } %></ul>
                </section>
                <section class="admin-panel ops-panel"><h2>대분류별 현재 재고</h2>
                    <% if(stockCategories.isEmpty()){ %><p class="ops-muted">취급 상품이 없습니다.</p><% } %>
                    <dl class="ops-values"><% for(Trend item:stockCategories){ %><dt><%= ProductView.escape(item.label) %></dt><dd><%= nf.format(item.total) %>종 · <%= nf.format(item.secondary) %>개</dd><% } %></dl>
                </section>
            </div>
        <% } %>
    </main>
    </div>
</body>
</html>
