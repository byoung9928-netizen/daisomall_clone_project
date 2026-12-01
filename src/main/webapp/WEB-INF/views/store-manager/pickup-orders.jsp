<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="java.util.List,java.util.Map,java.text.NumberFormat,java.util.Locale,java.time.LocalDateTime,java.time.ZoneId,java.time.Duration" %>
<%@ page import="daiso.product.controller.StoreManagerInventoryController,daiso.product.dao.StoreManagerOperationsDAO.Pickup,daiso.product.dao.StoreManagerOperationsDAO.Item,daiso.product.dao.StoreManagerOperationsDAO.PickupTotals,daiso.product.dao.StoreManagerOperationsDAO.PickupState" %>
<%
    List<Pickup> orders = (List<Pickup>) request.getAttribute("pickupOrders");
    PickupTotals totals=(PickupTotals) request.getAttribute("pickupTotals");
    Map<String,String> filters=(Map<String,String>) request.getAttribute("pickupFilters");
    NumberFormat nf=NumberFormat.getIntegerInstance(Locale.KOREA);
    LocalDateTime now=LocalDateTime.now(ZoneId.of("Asia/Seoul"));
%>
<!DOCTYPE html>
<html lang="ko">
<head>
    <%@ include file="operations-head.jspf" %>
<link rel="stylesheet" href="${pageContext.request.contextPath}/assets/css/store-pickup.css">
</head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content pickup-page store-operations store-manager-inventory" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">픽업 주문 관리</h1>

        <section class="pickup-panel" aria-labelledby="pickup-heading">
            <div class="pickup-toolbar">
                <h2 id="pickup-heading">픽업 수령 확인</h2>
                <div class="pickup-actions">
                    <button type="button" class="button primary" id="startPickupScan">픽업 QR 스캔</button>
                    <button type="button" class="button secondary" id="stopPickupScan" hidden>카메라 닫기</button>
                </div>
            </div>
            <video id="pickupCamera" playsinline muted hidden width="320" aria-label="픽업 QR 스캔 카메라"></video>
            <details class="pickup-manual">
                <summary>픽업 코드 직접 입력</summary>
                <form id="manualPickupForm">
                    <label class="pickup-field">
                        픽업 코드 (43자)
                        <input type="text" name="token" minlength="43" maxlength="43"
                               pattern="[A-Za-z0-9_\-]{43}" autocomplete="off" spellcheck="false" required>
                    </label>
                    <button class="button secondary" type="submit">주문 확인</button>
                </form>
            </details>
            <p id="pickupScanMessage" role="status"></p>
        </section>

        <dialog id="pickupApproval" class="pickup-dialog" aria-labelledby="pickup-approval-title">
            <form id="pickupApprovalForm" method="post"
                  action="${pageContext.request.contextPath}/app/store-manager/pickup-orders/status"
                  data-scan-url="${pageContext.request.contextPath}/app/store-manager/pickup-orders/scan">
                <h2 id="pickup-approval-title">픽업 수령 승인</h2>
                <p id="pickupApprovalOrder"></p>
                <input type="hidden" name="csrf" value="<%= ProductView.escape(request.getAttribute("storeManagerCsrf")) %>">
                <input type="hidden" name="orderNo">
                <input type="hidden" name="pickupToken">
                <input type="hidden" name="action" value="complete">
                <label class="pickup-field">
                    매장 관리자 승인 비밀번호
                    <input type="password" name="approvalPassword" autocomplete="current-password" required>
                </label>
                <div class="pickup-actions">
                    <button type="button" class="button secondary" id="cancelPickupApproval">취소</button>
                    <button type="submit" class="button primary">수령 완료</button>
                </div>
            </form>
        </dialog>

        <p class="ops-muted">준비·수령 대기는 전체 미처리 주문을 집계합니다. 취소·환불은 실제 처리일을 사용합니다.</p>
        <div class="admin-stats store-inventory-cards" aria-label="픽업 주문 현황">
            <a class="admin-stat" href="<%= storeManagerBase %>pickup-orders?state=WAITING" <%= "WAITING".equals(filters.get("state")) ? "aria-current=\"true\"" : "" %>>
                <span class="store-card-label">준비 대기</span><span class="store-card-value"><strong><%= nf.format(totals.waiting) %></strong><span>건</span></span></a>
            <a class="admin-stat" href="<%= storeManagerBase %>pickup-orders?state=READY" <%= "READY".equals(filters.get("state")) ? "aria-current=\"true\"" : "" %>>
                <span class="store-card-label">수령 대기</span><span class="store-card-value"><strong><%= nf.format(totals.ready) %></strong><span>건</span></span></a>
            <a class="admin-stat" href="<%= storeManagerBase %>pickup-orders?state=PICKED_UP<%= totals.completedToday==null?"":"&amp;completedToday=1" %>" <%= "PICKED_UP".equals(filters.get("state")) ? "aria-current=\"true\"" : "" %>>
                <span class="store-card-label">오늘 수령 완료</span>
                <% if(totals.completedToday==null){ %><span class="ops-muted">시각 저장 준비 중 · 전체 완료 보기</span>
                <% } else { %><span class="store-card-value"><strong><%= nf.format(totals.completedToday) %></strong><span>건</span></span><% } %></a>
            <a class="admin-stat" href="<%= storeManagerBase %>pickup-orders?state=CLOSED&amp;closedToday=1" <%= "1".equals(filters.get("closedToday")) ? "aria-current=\"true\"" : "" %>>
                <span class="store-card-label">오늘 취소·환불</span><span class="store-card-value"><strong><%= nf.format(totals.closedToday) %></strong><span>건</span></span></a>
        </div>
        <% if ("1".equals(filters.get("completedToday"))) { %><p class="ops-muted">한국 시간 기준 오늘 실제 수령 시각이 기록된 주문입니다. <a href="<%= storeManagerBase %>pickup-orders?state=PICKED_UP">전체 수령 완료</a></p><% } %>
        <% if ("1".equals(filters.get("closedToday"))) { %><p class="ops-muted">오늘 처리된 취소·환불 주문을 표시합니다.</p><% } %>
        <form class="admin-search store-inventory-filters" method="get" action="<%= storeManagerBase %>pickup-orders">
            <label class="field store-search-main">주문번호 또는 상품명<input type="search" name="q" maxlength="120" value="<%= ProductView.escape(filters.get("q")) %>"></label>
            <label class="field">픽업 상태<select name="state">
            <% for(PickupState option:PickupState.values()){ %>
                <option value="<%= option.name() %>" <%= option.name().equals(filters.get("state")) ? "selected" : "" %>><%= option.label %></option>
            <% } %></select></label>
            <label class="field">정렬<select name="sort"><option value="">최신 접수순</option><option value="oldest" <%= "oldest".equals(filters.get("sort")) ? "selected" : "" %>>오래된 접수순</option></select></label>
            <%@ include file="period-fields.jspf" %>
            <div class="store-search-actions"><button class="button primary">조회</button> <a class="button secondary" href="<%= storeManagerBase %>pickup-orders">초기화</a></div>
        </form>
        <div class="ops-heading"><h2>주문 목록</h2><span>검색 결과 <strong><%= nf.format(request.getAttribute("pickupTotal")) %>건</strong></span></div>
        <div class="admin-table-scroll ops-table">
            <table class="admin-table">
                <thead><tr><th>주문번호</th><th>접수 시각</th><th>주문 상품</th><th>수량</th><th>결제 금액</th><th>상태</th><th>대기</th><th>관리</th></tr></thead>
                <tbody>
                <% if(orders.isEmpty()){ %><tr><td colspan="8">조건에 맞는 픽업 주문이 없습니다.</td></tr><% }
                   int orderIndex=0;
                   for(Pickup order:orders){ orderIndex++; %>
                    <tr><td><%= ProductView.escape(order.number) %></td>
                        <td><%= StoreManagerInventoryController.recordedTime(order.created) %></td>
                        <td><%= order.items.isEmpty() ? "상품 기록 없음" : ProductView.escape(order.items.get(0).name) %>
                            <% if(order.items.size()>1){ %> 외 <%= order.items.size()-1 %>종<% } %></td>
                        <td><%= nf.format(order.quantity()) %>개</td><td><%= nf.format(order.amount) %>원</td>
                        <td><span class="ops-pill"><%= order.label() %></span></td>
                        <td><%= order.waiting() && order.approved!=null ? nf.format(Math.max(0,Duration.between(order.approved,now).toMinutes()))+"분" : "—" %></td>
                        <td><button type="button" class="button secondary" data-ops-open="pickup-order-<%= orderIndex %>"><%= order.waiting() ? "상세 · 준비" : "상세 보기" %></button></td></tr>
                <% } %>
                </tbody>
            </table>
        </div>
        <% orderIndex=0; for(Pickup order:orders){ orderIndex++; %>
            <dialog class="store-inventory-dialog ops-dialog" id="pickup-order-<%= orderIndex %>" aria-label="픽업 주문 상세">
                <form method="post" action="<%= storeManagerBase %>pickup-orders/status" data-pickup-checklist>
                    <header class="store-inventory-dialog-header"><h2>픽업 주문 상세</h2><button type="button" class="button secondary" data-ops-close>닫기</button></header>
                    <div class="store-dialog-content">
                        <p><strong><%= ProductView.escape(order.number) %></strong> · <%= order.label() %></p>
                        <dl class="ops-values">
                            <dt>수령인</dt><dd><%= ProductView.escape(order.recipient) %></dd>
                            <dt>결제 금액</dt><dd><%= nf.format(order.amount) %>원</dd>
                            <dt>접수</dt><dd><%= StoreManagerInventoryController.recordedTime(order.created) %></dd>
                            <dt>결제 승인</dt><dd><%= order.approved==null ? "미기록" : StoreManagerInventoryController.recordedTime(order.approved) %></dd>
                            <% if(order.closed!=null){ %><dt>취소·환불 처리</dt><dd><%= StoreManagerInventoryController.recordedTime(order.closed) %></dd><% } %>
                        </dl>
                        <ol class="ops-pickup-steps" aria-label="픽업 진행 시각">
                            <li><strong>접수</strong><small><%= StoreManagerInventoryController.recordedTime(order.created) %></small></li>
                            <li><strong>준비 완료</strong><small><%= order.prepared==null ? (order.waiting()?"준비 대기": "시각 미기록") : StoreManagerInventoryController.recordedTime(order.prepared) %></small></li>
                            <li><strong>수령 완료</strong><small><%= order.completed==null ? ("PICKED_UP".equals(order.pickupStatus)?"시각 미기록":"수령 전") : StoreManagerInventoryController.recordedTime(order.completed) %></small></li>
                        </ol>
                        <ul class="ops-items">
                        <% for(Item item:order.items){ %>
                            <li><img class="store-inventory-thumb" src="<%= ProductView.image(request.getContextPath(),item.image) %>" width="44" height="44" alt="">
                                <div><strong><%= ProductView.escape(item.name) %></strong><small><%= nf.format(item.quantity) %>개 · 개당 <%= nf.format(item.price) %>원</small></div>
                                <% if(order.waiting()){ %><label class="ops-check"><input type="checkbox" required> 준비 확인</label><% } %>
                            </li>
                        <% } %>
                        </ul>
                    </div>
                    <footer class="store-dialog-footer">
                        <% if(order.waiting() && !order.items.isEmpty()){ %>
                            <input type="hidden" name="csrf" value="<%= ProductView.escape(request.getAttribute("storeManagerCsrf")) %>">
                            <input type="hidden" name="orderNo" value="<%= ProductView.escape(order.number) %>">
                            <button class="button primary" type="submit" name="action" value="ready" disabled>준비 완료</button>
                        <% } else { %>
                            <button class="button secondary" type="button" data-ops-close>닫기</button>
                        <% } %>
                    </footer>
                </form>
            </dialog>
        <% } %>
        <% daiso.product.controller.InventoryPagination inventoryPagination = (daiso.product.controller.InventoryPagination) request.getAttribute("pickupPagination");
           request.setAttribute("adminPaginationBoundaryControls", Boolean.TRUE); %>
        <%@ include file="../admin/inventory-pagination.jspf" %>

    </main>
    </div>
    <script src="https://cdn.jsdelivr.net/npm/@zxing/browser@0.1.5/umd/zxing-browser.min.js"></script>
<script>
    const startButton = document.getElementById("startPickupScan");
    const stopButton = document.getElementById("stopPickupScan");
    const camera = document.getElementById("pickupCamera");
    const message = document.getElementById("pickupScanMessage");
    const approval = document.getElementById("pickupApproval");
    const form = document.getElementById("pickupApprovalForm");

    const manualForm = document.getElementById("manualPickupForm");
    const manualSubmit = manualForm.querySelector("button");
    manualForm.addEventListener("submit", event => {
        event.preventDefault();
        if (startButton.disabled) return;
        void openApproval(manualForm.elements.token.value);
    });

    let scanning = false;
    let controls;

    function stopCamera() {
        scanning = false;
        controls?.stop();
        controls = undefined;
        camera.hidden = true;
        stopButton.hidden = true;
        startButton.disabled = false;
        manualSubmit.disabled = false;
    }

    async function openApproval(pickupToken) {
        message.textContent = "픽업 주문을 확인하는 중입니다.";
        startButton.disabled = true;
        manualSubmit.disabled = true;
        try {
            const response = await fetch(form.dataset.scanUrl, {
                method: "POST",
                body: new URLSearchParams({
                    csrf: form.elements.namedItem("csrf").value,
                    pickupToken
                })
            });

            const result = await response.text();
            if (!response.ok) {
                message.textContent = result;
                return;
            }

            form.elements.namedItem("orderNo").value = result.trim();
            form.elements.namedItem("pickupToken").value = pickupToken;
            document.getElementById("pickupApprovalOrder").textContent =
                "주문번호 " + result.trim();
            message.textContent = "";
            manualForm.reset();
            approval.showModal();
            form.elements.namedItem("approvalPassword").focus();
        } catch {
            message.textContent = "주문 확인에 실패했습니다. 다시 시도해 주세요.";
        } finally {
            startButton.disabled = false;
            manualSubmit.disabled = false;
        }
    }

    startButton.addEventListener("click", async () => {
        if (!window.ZXingBrowser) {
            message.textContent = "QR 카메라 모듈을 불러오지 못했습니다. 발급된 픽업 코드를 직접 입력해 주세요.";
            return;
        }
        scanning = true;
        startButton.disabled = true;
        manualSubmit.disabled = true;
        camera.hidden = false;
        message.textContent = "";

        try {
            const reader = new ZXingBrowser.BrowserQRCodeReader();
            const activeControls = await reader.decodeFromVideoDevice(
                undefined, camera, (result, error, scannerControls) => {
                    if (!result || !scanning) return;
                    controls = scannerControls;
                    stopCamera();
                    void openApproval(result.getText().trim());
                });

            if (!scanning) {
                activeControls.stop();
                return;
            }
            controls = activeControls;
            stopButton.hidden = false;
        } catch {
            stopCamera();
            message.textContent = "카메라를 열지 못했습니다. 카메라 권한을 확인해 주세요.";
        }
    });

    stopButton.addEventListener("click", stopCamera);
    document.getElementById("cancelPickupApproval")
        .addEventListener("click", () => approval.close());
    approval.addEventListener("close", () => form.reset());
</script>
</body>
</html>
