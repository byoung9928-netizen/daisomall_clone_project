<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="java.util.List,java.util.Map,java.text.NumberFormat,java.util.Locale,daiso.product.controller.StoreManagerInventoryController" %>
<%@ page import="daiso.product.dao.StoreInventoryDAO.History,daiso.product.dao.StoreInventoryDAO.HistoryBucket,daiso.product.dao.StoreInventoryDAO.HistoryStatistics" %>
<%
    List<History> history = (List<History>) request.getAttribute("storeManagerHistory");
    Map<String,String> filters = (Map<String,String>) request.getAttribute("historyFilters");
    HistoryStatistics stats = (HistoryStatistics) request.getAttribute("historyStats");
    NumberFormat nf = NumberFormat.getIntegerInstance(Locale.KOREA);
    HistoryBucket sum = stats.total;
    long maxChange = stats.byDate.values().stream().mapToLong(bucket -> Math.max(bucket.increase,bucket.decrease)).max().orElse(0);
%>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %></head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations store-manager-inventory" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">재고 변경 이력</h1>
        <div class="admin-stats store-inventory-cards" aria-label="재고 변경 집계">
            <% String[] titles={"변경 건수","증가량","감소량","순변동량"}; long[] values={sum.count,sum.increase,sum.decrease,sum.increase-sum.decrease};
               for(int n=0;n<titles.length;n++){ %>
                <div class="admin-stat"><span class="store-card-label"><%= titles[n] %></span>
                    <span class="store-card-value"><strong><%= nf.format(values[n]) %></strong><span><%= n==0 ? "건" : "개" %></span></span></div>
            <% } %>
        </div>
        <form class="admin-search store-inventory-filters" method="get" action="<%= storeManagerBase %>history">
            <label class="field store-search-main">상품 검색
                <input type="search" name="q" maxlength="120" placeholder="상품명 또는 품번" value="<%= ProductView.escape(filters.get("q")) %>">
            </label>
            <label class="field">상품 ID
                <input type="text" name="product" maxlength="100" value="<%= ProductView.escape(filters.get("product")) %>">
            </label>
            <label class="field">변경 유형
                <select name="historyType">
                    <% for (String type : new java.util.TreeSet<>(daiso.product.dao.StoreInventoryDAO.HistoryFilter.TYPES)) { %>
                        <option value="<%= type %>" <%= type.equals(filters.get("historyType")) ? "selected" : "" %>><%= History.label(type) %></option>
                    <% } %>
                </select>
            </label>
            <label class="field">관리자 로그인 ID
                <input name="actor" maxlength="100" value="<%= ProductView.escape(filters.get("actor")) %>">
            </label>
            <label class="field">정렬
                <select name="sort"><option value="">최신순</option><option value="oldest" <%= "oldest".equals(filters.get("sort")) ? "selected" : "" %>>오래된순</option></select>
            </label>
            <%@ include file="period-fields.jspf" %>
            <div class="store-search-actions"><button class="button primary">조회</button> <a class="button secondary" href="<%= storeManagerBase %>history">초기화</a></div>
        </form>

        <div class="ops-grid">
            <section class="admin-panel ops-panel">
                <h2><%= managerPeriod.hourly() ? "시간별" : "일별" %> 재고 변동</h2>
                <% if (stats.byDate.isEmpty()) { %><p class="ops-muted">선택한 기간에 기록된 변경이 없습니다.</p><% } %>
                <ul class="ops-bars">
                    <% for (HistoryBucket bucket : stats.byDate.values()) { %>
                        <li><span><%= bucket.label %></span><div>
                            <meter max="<%= Math.max(1, maxChange) %>" value="<%= bucket.increase %>" aria-label="<%= bucket.label %> 증가"></meter>
                            <meter class="ops-negative" max="<%= Math.max(1, maxChange) %>" value="<%= bucket.decrease %>" aria-label="<%= bucket.label %> 감소"></meter>
                        </div><strong>+<%= nf.format(bucket.increase) %> / −<%= nf.format(bucket.decrease) %>개</strong></li>
                    <% } %>
                </ul>
            </section>
            <section class="admin-panel ops-panel">
                <h2>변경 유형별 건수</h2>
                <% if (stats.byType.isEmpty()) { %><p class="ops-muted">조건에 맞는 이력이 없습니다.</p><% } %>
                <dl class="ops-values">
                    <% for (HistoryBucket bucket : stats.byType.values()) { %>
                        <dt><%= ProductView.escape(bucket.label) %></dt><dd><%= nf.format(bucket.count) %>건</dd>
                    <% } %>
                </dl>
            </section>
        </div>

        <div class="ops-heading"><h2>변경 내역</h2><div class="store-manager-quick-links">
            <a class="button secondary" href="<%= request.getAttribute("historyCsv") %>">검색 결과 CSV</a>
            <a class="button secondary" href="<%= storeManagerBase %>inventory">재고 관리</a>
            <a class="button secondary" href="<%= storeManagerBase %>assortment">취급 상품 관리</a>
        </div></div>
        <div class="admin-table-scroll ops-table">
            <table class="admin-table">
                <thead><tr><th>시각</th><th>상품명 · 품번</th><th>변경 유형</th><th>변경 전 → 후</th><th>처리자</th><th>관리</th></tr></thead>
                <tbody>
                <% if(history.isEmpty()){ %><tr><td colspan="6">재고 변경 이력이 없습니다.</td></tr><% }
                   int detailIndex=0;
                   for(History entry:history){ detailIndex++; %>
                    <tr><td><%= StoreManagerInventoryController.recordedTime(entry.date) %></td>
                        <td><strong><%= ProductView.escape(entry.name) %></strong><small><%= ProductView.escape(entry.code) %></small></td>
                        <td><%= ProductView.escape(entry.type) %></td>
                        <td><%= nf.format(entry.before) %> → <%= nf.format(entry.after) %>개</td>
                        <td><%= ProductView.escape(entry.actorLabel()) %></td>
                        <td><button class="button secondary" type="button" data-ops-open="history-<%= detailIndex %>">상세 보기</button></td></tr>
                <% } %>
                </tbody>
            </table>
        </div>
        <% detailIndex=0; for(History entry:history){ detailIndex++; %>
            <dialog class="store-inventory-dialog ops-dialog" id="history-<%= detailIndex %>" aria-label="변경 이력 상세">
                <form method="dialog">
                    <header class="store-inventory-dialog-header"><h2>변경 이력 상세</h2><button class="button secondary">닫기</button></header>
                    <div class="store-dialog-content">
                        <h3><%= ProductView.escape(entry.name) %></h3>
                        <dl class="ops-values">
                            <dt>상품 ID · 품번</dt><dd><%= ProductView.escape(entry.reference) %> · <%= ProductView.escape(entry.code) %></dd>
                            <dt>변경 유형</dt><dd><%= ProductView.escape(entry.type) %></dd>
                            <dt>재고</dt><dd><%= entry.before %> → <%= entry.after %>개</dd>
                            <% if(entry.beforeThreshold!=null){ %><dt>부족 기준</dt><dd><%= entry.beforeThreshold %> → <%= entry.afterThreshold %>개</dd><% } %>
                            <dt>처리자</dt><dd><%= ProductView.escape(entry.actorLabel()) %></dd>
                            <dt>변경 시각</dt><dd><%= StoreManagerInventoryController.recordedTime(entry.date) %></dd>
                            <dt>변경 사유</dt><dd><%= ProductView.escape(entry.reason) %></dd>
                            <% if(entry.orderNo!=null){ %><dt>주문번호</dt><dd><a href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/pickup-orders",Map.of("q",entry.orderNo)) %>"><%= ProductView.escape(entry.orderNo) %></a></dd><% } %>
                            <% if(entry.transferId!=null){ %><dt>이동 참조</dt><dd><%= ProductView.escape(entry.transferId) %></dd><% } %>
                        </dl>
                    </div>
                </form>
            </dialog>
        <% } %>
        <% daiso.product.controller.InventoryPagination inventoryPagination =
                (daiso.product.controller.InventoryPagination) request.getAttribute("storeManagerHistoryPagination");
           request.setAttribute("adminPaginationBoundaryControls", Boolean.TRUE);
           request.setAttribute("adminPaginationLabel", "재고 변경 이력 페이지"); %>
        <%@ include file="../admin/inventory-pagination.jspf" %>
    </main>
    </div>
</body>
</html>
