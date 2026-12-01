<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="java.time.OffsetDateTime,java.time.format.DateTimeFormatter,java.text.NumberFormat,java.util.Locale,java.util.List" %>
<%@ page import="daiso.product.dao.StoreInventoryDAO.Summary,daiso.product.dao.StoreInventoryDAO.History,daiso.product.controller.StoreManagerInventoryController" %>
<%@ page import="daiso.product.dao.StoreManagerOperationsDAO.Pickup,daiso.product.dao.StoreManagerOperationsDAO.PickupTotals" %>
<%
    OffsetDateTime checkedAt = (OffsetDateTime) request.getAttribute("storeManagerCheckedAt");
    Summary summary = (Summary) request.getAttribute("stockSummary");
    PickupTotals totals = (PickupTotals) request.getAttribute("pickupTotals");
    List<Pickup> recent = (List<Pickup>) request.getAttribute("recentPickups");
    List<History> changes = (List<History>) request.getAttribute("recentHistory");
    NumberFormat nf = NumberFormat.getIntegerInstance(Locale.KOREA);
    long normal = summary.kinds - summary.low - summary.soldOut;
    double normalShare = summary.kinds == 0 ? 0 : normal * 100.0 / summary.kinds;
    double lowEdge = summary.kinds == 0 ? 0 : (normal + summary.low) * 100.0 / summary.kinds;
%>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %></head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations store-manager-inventory ops-dashboard" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">매장 대시보드</h1>
        <div class="ops-heading"><p><strong><%= ProductView.escape(request.getAttribute("storeManagerName")) %></strong>
            · 조회 시각 <time datetime="<%= checkedAt %>"><%= checkedAt.format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")) %></time> (한국 시간)</p>
            <a class="button secondary" href="<%= storeManagerBase %>dashboard">새로고침</a>
        </div>
        <div class="admin-stats store-inventory-cards" aria-label="핵심 현황">
            <% String[] label={"취급 상품","재고 부족","품절 상품","픽업 준비 대기"};
               String[] links={"inventory","inventory?state=LOW","inventory?state=SOLD_OUT","pickup-orders?state=WAITING"};
               String[] kind={"NORMAL","LOW","SOLD_OUT","ALL"};
               long[] values={summary.kinds,summary.low,summary.soldOut,totals.waiting};
               for(int n=0;n<label.length;n++){ %>
                <a class="admin-stat" href="<%= storeManagerBase + links[n] %>" data-stock-kind="<%= kind[n] %>">
                    <span class="store-card-label"><%= label[n] %></span><span class="store-card-value"><strong><%= nf.format(values[n]) %></strong><span><%= n==3 ? "건":"종" %></span></span>
                </a>
            <% } %>
        </div>
        <div class="ops-grid">
            <section class="admin-panel ops-panel">
                <div class="ops-heading"><h2>픽업 주문</h2><a class="button secondary" href="<%= storeManagerBase %>pickup-orders">픽업 주문 관리</a></div>
                <dl class="ops-values">
                    <dt>준비 대기</dt><dd><a href="<%= storeManagerBase %>pickup-orders?state=WAITING"><%= nf.format(totals.waiting) %>건</a></dd>
                    <dt>수령 대기</dt><dd><a href="<%= storeManagerBase %>pickup-orders?state=READY"><%= nf.format(totals.ready) %>건</a></dd>
                    <dt>오늘 수령 완료</dt><dd>
                        <% if(totals.completedToday!=null){ %><a href="<%= storeManagerBase %>pickup-orders?state=PICKED_UP&amp;completedToday=1"><%= nf.format(totals.completedToday) %>건</a>
                        <% } else { %>시각 저장 준비 중 · <a href="<%= storeManagerBase %>pickup-orders?state=PICKED_UP">전체 완료 보기</a><% } %>
                    </dd>
                    <dt>오늘 취소·환불</dt><dd><a href="<%= storeManagerBase %>pickup-orders?state=CLOSED&amp;closedToday=1"><%= nf.format(totals.closedToday) %>건</a></dd>
                </dl>
                <h3>최근 준비 대기</h3>
                <% if(recent.isEmpty()){ %><p class="ops-muted">준비 대기 중인 주문이 없습니다.</p><% } %>
                <ul class="ops-items">
                <% for(Pickup pickup:recent){ %><li><div>
                    <a href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/pickup-orders", java.util.Map.of("state","WAITING","q",pickup.number)) %>"><%= ProductView.escape(pickup.number) %></a>
                    <small><%= StoreManagerInventoryController.recordedTime(pickup.created) %> · <%= pickup.quantity() %>개</small>
                </div></li><% } %>
                </ul>
            </section>
            <section class="admin-panel ops-panel">
                <h2>취급 상품 재고 분포</h2>
                <% if(summary.kinds>0){ %>
                    <div class="ops-donut ops-stock-donut" aria-hidden="true" data-stock-donut data-normal="<%= normalShare %>" data-low="<%= lowEdge %>" style="--slice-a:<%= normalShare %>%;--slice-b:<%= lowEdge %>%"><strong><%= nf.format(summary.kinds) %>종</strong></div>
                <% } else { %><p class="ops-muted">취급 상품이 없습니다.</p><% } %>
                <div class="ops-legend">
                    <a data-color="normal" href="<%= storeManagerBase %>inventory?state=NORMAL">정상 <strong><%= nf.format(normal) %>종</strong></a>
                    <a data-color="low" href="<%= storeManagerBase %>inventory?state=LOW">부족 <strong><%= nf.format(summary.low) %>종</strong></a>
                    <a data-color="out" href="<%= storeManagerBase %>inventory?state=SOLD_OUT">품절 <strong><%= nf.format(summary.soldOut) %>종</strong></a>
                </div>
            </section>
            <section class="admin-panel ops-panel"><div class="ops-heading"><h2>재고 관리 필요 상품</h2><a class="button secondary" href="<%= storeManagerBase %>inventory">재고 관리</a></div>
                <%@ include file="attention-table.jspf" %>
            </section>
            <section class="admin-panel ops-panel"><div class="ops-heading"><h2>최근 재고 변경 이력</h2><a class="button secondary" href="<%= storeManagerBase %>history">전체 이력</a></div>
                <% if(changes.isEmpty()){ %><p class="ops-muted">기록된 변경 이력이 없습니다.</p><% } %>
                <ul class="ops-items">
                <% for(History entry:changes){ long delta=(long)entry.after-entry.before; %>
                    <li><div><strong><a href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/history",java.util.Map.of("product",entry.reference)) %>"><%= ProductView.escape(entry.name) %></a></strong>
                        <small><%= ProductView.escape(entry.type) %> · <%= delta>0 ? "+" : "" %><%= nf.format(delta) %>개 · <%= ProductView.escape(entry.actorLabel()) %></small>
                        <small><%= StoreManagerInventoryController.recordedTime(entry.date) %></small></div></li>
                <% } %>
                </ul>
            </section>
        </div>
    </main>
    </div>
</body>
</html>
