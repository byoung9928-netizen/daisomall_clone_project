<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="java.text.NumberFormat,java.util.Locale,java.util.List,java.util.Map,java.util.TreeMap,java.time.LocalDateTime,java.time.temporal.ChronoUnit,java.time.format.DateTimeFormatter" %>
<%@ page import="daiso.product.dao.StoreManagerOperationsDAO.Trend,daiso.product.dao.StoreManagerOperationsDAO.Sale,daiso.product.dao.StoreManagerOperationsDAO.Performance,daiso.product.dao.StoreInventoryDAO.Summary" %>
<%@ page import="daiso.product.dao.StoreManagerDemoSalesDAO.Totals,daiso.product.dao.StoreManagerDemoSalesDAO.Product,daiso.product.dao.StoreManagerDemoSalesDAO.Category,daiso.product.dao.StoreManagerOperationsDAO.PickupDurations" %>
<%!
    private String elapsed(Long seconds,long count) {
        return seconds==null ? "기록 없음" : (seconds/60)+"분 "+(seconds%60)+"초 · "+count+"건";
    }
    private String ratio(long count, long total) {
        return total == 0 ? "집계 없음" : String.format(Locale.KOREA, "%.1f%%", count * 100.0 / total);
    }
%>
<%
    String tab=(String)request.getAttribute("performanceTab");
    NumberFormat nf=NumberFormat.getIntegerInstance(Locale.KOREA);
    Performance result=(Performance)request.getAttribute("performance");
    boolean demoEnabled=Boolean.TRUE.equals(request.getAttribute("demoEnabled"));
    boolean demo=Boolean.TRUE.equals(request.getAttribute("demoIncluded"));
    String demoValue=demo?"1":"";
    String chosenCategory=request.getParameter("category")==null?"":request.getParameter("category");
    String top="10".equals(request.getParameter("top"))?"10":"5";
%>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %>
    <% if("products".equals(tab)){ %><script src="${pageContext.request.contextPath}/assets/js/common/admin-product-suggestions.js" defer></script><% } %>
</head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations store-manager-inventory" id="store-manager-content" tabindex="-1" data-admin-query="store-performance">
        <h1 class="page-title">매장 성과 분석</h1>
        <% if(demo){ %><p class="ops-preview ops-demo-notice">오프라인 시연 데이터를 포함했습니다. 보라색은 시연 판매이며 픽업 운영과 실제 재고에는 반영되지 않습니다.</p><% } %>
        <form class="admin-search store-inventory-filters ops-performance-filter" method="get" action="<%= storeManagerBase %>performance">
            <%@ include file="period-fields.jspf" %>
            <input type="hidden" name="tab" value="<%= tab %>">
            <% if(demoEnabled){ %><label class="field">조회 데이터<select name="demo">
                <option value="" <%= demo?"":"selected" %>>실제 픽업만</option>
                <option value="1" <%= demo?"selected":"" %>>오프라인 시연 포함</option>
            </select></label><% } %>
            <% if("products".equals(tab)){ %>
                <div class="field store-search-main admin-product-suggest" data-admin-suggestions="<%= storeManagerBase %>performance/suggestions"
                     data-suggest-filters="period start end demo category rank" data-suggest-stock-label="매장 재고">
                    <label for="ops-product-search">상품 검색</label>
                    <input id="ops-product-search" type="search" name="q" maxlength="120" autocomplete="off"
                        value="<%= ProductView.escape(request.getParameter("q")) %>" placeholder="상품명·품번·상품 ID">
                    <input type="hidden" name="selectedProductId" value="<%= ProductView.escape(request.getParameter("selectedProductId")) %>">
                    <div class="admin-product-suggest-panel" data-admin-suggest-panel hidden>
                        <p data-admin-suggest-status role="status" hidden></p>
                        <ul id="ops-product-suggestions" role="listbox" aria-label="판매 상품 추천"></ul>
                    </div>
                </div>
                <label class="field">순위 기준<select name="rank"><option value="">상품 매출</option><option value="units" <%= "units".equals(request.getParameter("rank")) ? "selected" : "" %>>판매량</option></select></label>
                <label class="field">표시 순위<select name="top"><option value="5">TOP 5</option><option value="10" <%= "10".equals(top)?"selected":"" %>>TOP 10</option></select></label>
                <label class="field">대분류<select name="category"><option value="">전체</option>
                    <% for(Category filterCategory:(List<Category>)request.getAttribute("saleCategories")){ if(!filterCategory.id.isEmpty()){ %>
                        <option value="<%= ProductView.escape(filterCategory.id) %>" <%= filterCategory.id.equals(chosenCategory)?"selected":"" %>><%= ProductView.escape(filterCategory.name) %></option>
                    <% }} %></select></label>
            <% } %>
            <div class="store-search-actions"><button class="button primary">조회</button></div>
        </form>
        <nav class="ops-tabs" aria-label="매장 성과 분석 메뉴">
            <% for(String[] item:new String[][]{{"overview","종합 성과"},{"products","상품 판매 분석"},{"pickup","픽업 운영 분석"},{"inventory","재고 운영 분석"}}){ %>
                <a class="button secondary" href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/performance",
                        Map.of("tab",item[0],"period",managerPeriod.preset,"start",managerPeriod.first.toString(),"end",managerPeriod.last.toString(),"demo",demoValue)) %>"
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
            Totals demoTotals=(Totals)request.getAttribute("demoTotals");
            Totals priorDemo=(Totals)request.getAttribute("previousDemoTotals");
            long demoNet=demoTotals==null?0:demoTotals.net;
            long combinedNet=net+demoNet;
            long combinedPrevious=previousNet+(priorDemo==null?0:priorDemo.net);
            long refunds=(Long)request.getAttribute("completedRefundTotal");
            TreeMap<String,long[]> series=new TreeMap<>();
            for(Trend row:sales){series.computeIfAbsent(row.label,key->new long[2])[0]=row.secondary;}
            List<Trend> offline=(List<Trend>)request.getAttribute("demoTrend");
            if(offline!=null){for(Trend row:offline){series.computeIfAbsent(row.label,key->new long[2])[1]=row.secondary;}}
            if(!series.isEmpty()){
                LocalDateTime stop=(LocalDateTime)request.getAttribute("observedSalesEnd");
                DateTimeFormatter fmt=DateTimeFormatter.ofPattern(managerPeriod.hourly()?"HH:00":"yyyy-MM-dd");
                for(LocalDateTime tick=managerPeriod.start();tick.isBefore(stop);tick=tick.plus(1,managerPeriod.hourly()?ChronoUnit.HOURS:ChronoUnit.DAYS)){
                    series.computeIfAbsent(tick.format(fmt),key->new long[2]);
                }
            }
            double pickupShare=combinedNet==0?0:net*100.0/combinedNet;
        %>
            <p class="ops-muted">결제 승인일 기준 상품 금액입니다. 취소·환불 완료 주문은 순매출·판매량에서 제외합니다. 픽업 수수료·포인트는 상품 매출에 포함하지 않습니다.</p>
            <div class="admin-stats store-inventory-cards">
                <% String[] labels={"총 상품 매출","순상품 매출","순판매 수량","픽업 순상품 매출","오프라인 시연 매출","완료 환불 금액"};
                   String[] values={nf.format(gross+(demoTotals==null?0:demoTotals.gross))+"원",nf.format(combinedNet)+"원",
                       nf.format(units+(demoTotals==null?0:demoTotals.units))+"개",nf.format(net)+"원",
                       demoTotals==null?(demoEnabled?"미포함":"저장 구조 미적용"):nf.format(demoNet)+"원",
                       nf.format(refunds+(demoTotals==null?0:demoTotals.refunds))+"원"};
                   for(int n=0;n<labels.length;n++){ %>
                    <div class="admin-stat"><span class="store-card-label"><%= labels[n] %></span><span class="store-card-value"><strong><%= values[n] %></strong></span></div>
                <% } %>
            </div>
            <div class="ops-grid">
                <section class="admin-panel ops-panel">
                    <h2><%= managerPeriod.hourly() ? "시간별" : "일별" %> 채널별 순상품 매출</h2>
                    <% if(series.isEmpty()){ %><p class="ops-muted">기간 내 상품 매출 기록이 없습니다.</p><% } else { %>
                        <div class="ops-line" data-store-line data-demo="<%= demo %>">
                            <canvas aria-label="채널별 순매출 그래프" role="img"></canvas>
                            <p class="ops-chart-tip" aria-live="polite"></p>
                            <div class="ops-chart-legend"><span>● 실제 픽업</span><% if(demo){ %><span>● 오프라인 시연</span><% } %></div>
                            <details><summary>날짜·시간별 수치</summary><ul class="ops-bars">
                            <% for(Map.Entry<String,long[]> point:series.entrySet()){ %>
                                <li data-point="<%= point.getKey() %>" data-first="<%= point.getValue()[0] %>" data-second="<%= point.getValue()[1] %>">
                                    <span><%= point.getKey() %></span><span>픽업 <%= nf.format(point.getValue()[0]) %>원</span>
                                    <% if(demo){ %><span>시연 <%= nf.format(point.getValue()[1]) %>원</span><% } %>
                                </li>
                            <% } %></ul></details>
                        </div>
                    <% } %>
                </section>
                <section class="admin-panel ops-panel">
                    <h2>이전 기간 및 채널 비교</h2>
                    <dl class="ops-values">
                        <dt>직전 동일 길이 순매출</dt><dd><%= nf.format(combinedPrevious) %>원</dd>
                        <dt>순매출 증감</dt><dd><%= combinedNet>combinedPrevious ? "+" : "" %><%= nf.format(combinedNet-combinedPrevious) %>원</dd>
                        <dt>순매출에서 제외한 픽업 상품 금액</dt><dd><%= nf.format(gross-net) %>원</dd>
                        <dt>픽업 결제 환불액</dt><dd><%= nf.format(refunds) %>원</dd>
                        <% if(demoTotals!=null){ %><dt>오프라인 시연 환불액</dt><dd><%= nf.format(demoTotals.refunds) %>원</dd><% } %>
                        <dt>실제 픽업 채널 비중</dt><dd><%= ratio(net,combinedNet) %></dd>
                        <% if(demo){ %><dt>오프라인 시연 채널 비중</dt><dd><%= ratio(demoNet,combinedNet) %></dd><% } %>
                    </dl>
                    <% if(combinedNet>0){ %><div class="ops-donut" aria-hidden="true" style="--donut:conic-gradient(#146c91 0 <%= pickupShare %>%, #7755bd <%= pickupShare %>% 100%)"><strong><%= nf.format(combinedNet) %>원</strong></div><% } %>
                    <p class="ops-muted">총매출과 순매출의 차이는 승인일 기준 취소·환불 주문의 상품 금액입니다. 완료 환불 금액은 선택 기간에 실제 환불이 처리된 결제 금액이므로 집계 시점과 금액 범위가 다릅니다.</p>
                </section>
            </div>
            <div class="ops-grid">
              <% for(String[] chart:new String[][]{{"기간별 순판매 수량","개","pickupUnitTrend","demoUnitTrend"},{"기간별 환불 금액","원","pickupRefundTrend","demoRefundTrend"}}){
                TreeMap<String,long[]> bars=new TreeMap<>();
                for(Trend item:(List<Trend>)request.getAttribute(chart[2])) bars.computeIfAbsent(item.label,k->new long[2])[0]=item.total;
                if(demo){for(Trend item:(List<Trend>)request.getAttribute(chart[3])) bars.computeIfAbsent(item.label,k->new long[2])[1]=item.total;}
                long maximum=bars.values().stream().mapToLong(point->Math.max(point[0],point[1])).max().orElse(1);
              %>
                <section class="admin-panel ops-panel">
                    <h2><%= chart[0] %></h2>
                    <% if(bars.isEmpty()){ %><p class="ops-muted">선택 기간에 해당 기록이 없습니다.</p><% } else { %>
                    <div class="ops-chart-legend"><span>● 실제 픽업</span><% if(demo){ %><span>● 오프라인 시연</span><% } %></div>
                    <ul class="ops-bars ops-channel-bars"><% for(Map.Entry<String,long[]> item:bars.entrySet()){ %>
                        <li><span><%= item.getKey() %></span><div>
                            <meter max="<%= Math.max(1,maximum) %>" value="<%= item.getValue()[0] %>" aria-label="실제 픽업"></meter>
                            <% if(demo){ %><meter class="demo" max="<%= Math.max(1,maximum) %>" value="<%= item.getValue()[1] %>" aria-label="오프라인 시연"></meter><% } %>
                        </div><strong><%= nf.format(item.getValue()[0]) %><%= demo?" / "+nf.format(item.getValue()[1]):"" %><%= chart[1] %></strong></li>
                    <% } %></ul><% } %>
                </section>
              <% } %>
            </div>
        <% } else if("products".equals(tab)){
            List<Product> sales=(List<Product>)request.getAttribute("salesProducts");
            List<Product> leaders=(List<Product>)request.getAttribute("bestSellers");
            List<Category> categories=(List<Category>)request.getAttribute("saleCategories");
            long sum=categories.stream().mapToLong(item->item.net).sum();
            String[] colors={"#b80024","#ff8f6f","#cc5e8c","#6558c4","#52a293","#b99454"};
            StringBuilder slices=new StringBuilder();
            long cumulative=0;
            for(int i=0;i<categories.size() && sum>0;i++){
                if(i>0) slices.append(',');
                long amount=categories.get(i).net;
                slices.append(colors[i%colors.length]).append(' ').append(cumulative*100.0/sum).append("% ");
                cumulative+=amount;
                slices.append(cumulative*100.0/sum).append('%');
            }
        %>
            <div class="ops-grid">
                <section class="admin-panel ops-panel"><h2>인기 상품 TOP <%= top %></h2>
                    <% if(leaders.isEmpty()){ %><p class="ops-muted">기간 내 판매 상품이 없습니다.</p><% } %>
                    <ol class="ops-ranking">
                    <% for(Product sell:leaders){ %><li><div class="ops-product-name"><img class="store-inventory-thumb" src="<%= ProductView.image(request.getContextPath(),sell.image) %>" alt="" width="44" height="44">
                        <div><strong><%= ProductView.escape(sell.name) %></strong><small><%= nf.format(sell.units) %>개 · <%= nf.format(sell.net) %>원</small></div>
                    </div></li><% } %>
                    </ol>
                </section>
                <section class="admin-panel ops-panel"><h2>대분류별 상품 매출</h2>
                    <% if(sum>0){ %><div class="ops-donut" aria-hidden="true" style="--donut:conic-gradient(<%= slices.toString() %>)"><strong><%= nf.format(sum) %>원</strong></div><% } %>
                    <% if(categories.isEmpty()){ %><p class="ops-muted">집계할 상품 매출이 없습니다.</p><% } %>
                    <dl class="ops-values">
                    <% for(Category item:categories){ %><dt><a href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/performance",
                        Map.of("tab","products","period",managerPeriod.preset,"start",managerPeriod.first.toString(),"end",managerPeriod.last.toString(),
                        "demo",demoValue,"category",item.id,"top",top,"rank","units".equals(request.getParameter("rank"))?"units":"")) %>"><%= ProductView.escape(item.name) %></a></dt>
                        <dd><%= nf.format(item.net) %>원 · <%= ratio(item.net,sum) %></dd><% } %>
                    </dl>
                </section>
            </div>
            <section class="admin-panel ops-panel">
                <h2>상품별 판매 내역</h2>
                <div class="admin-table-scroll ops-table"><table class="admin-table">
                    <thead><tr><th>상품명 · 품번</th><th>카테고리</th><th>순판매량</th><th>총 / 순매출</th><th>매장 재고 · 취급 상태</th><th>상세</th></tr></thead>
                    <tbody>
                    <% if(sales.isEmpty()){ %><tr><td colspan="6">조건에 맞는 판매 상품이 없습니다.</td></tr><% }
                       int index=0;
                       for(Product sell:sales){ index++; %>
                        <tr><td><div class="ops-product-name"><img class="store-inventory-thumb" src="<%= ProductView.image(request.getContextPath(),sell.image) %>" alt="" width="44" height="44">
                            <div><strong><%= ProductView.escape(sell.name) %></strong><small><%= ProductView.escape(sell.code) %></small></div></div></td>
                            <td><%= ProductView.escape(sell.category) %></td><td><%= nf.format(sell.units) %>개</td><td><%= nf.format(sell.gross) %> / <%= nf.format(sell.net) %>원</td>
                            <td><%= sell.stock==null?"미취급":nf.format(sell.stock)+"개 · "+(Boolean.TRUE.equals(sell.carried)?"취급 중":"취급 종료") %></td>
                            <td><button type="button" class="button secondary" data-ops-open="sale-<%= index %>">상세 분석</button></td></tr>
                    <% } %>
                    </tbody>
                </table></div>
                <nav class="store-manager-quick-links ops-pages" aria-label="상품 판매 페이지">
                    <% if(request.getAttribute("salesPrevious")!=null){ %><a class="button secondary" href="<%= request.getAttribute("salesPrevious") %>">이전</a><% } %>
                    <% if(request.getAttribute("salesNext")!=null){ %><a class="button secondary" href="<%= request.getAttribute("salesNext") %>">다음</a><% } %>
                </nav>
                <% index=0;for(Product sell:sales){index++; %>
                    <dialog class="store-inventory-dialog ops-dialog" id="sale-<%= index %>" aria-label="상품 상세 분석">
                        <form method="dialog">
                            <header class="store-inventory-dialog-header"><h2>상품 상세 분석</h2><button class="button secondary">닫기</button></header>
                            <div class="store-dialog-content">
                                <h3><%= ProductView.escape(sell.name) %></h3>
                                <dl class="ops-values">
                                    <dt>상품 ID · 품번</dt><dd><%= ProductView.escape(sell.id) %> · <%= ProductView.escape(sell.code) %></dd>
                                    <dt>판매량</dt><dd><%= nf.format(sell.units) %>개</dd>
                                    <dt>실제 픽업 순매출</dt><dd><%= nf.format(sell.pickup) %>원</dd>
                                    <% if(demo){ %><dt>오프라인 시연 순매출</dt><dd><%= nf.format(sell.offline) %>원</dd>
                                    <dt>오프라인 시연 환불</dt><dd><%= nf.format(sell.offlineRefund) %>원</dd><% } %>
                                    <dt>픽업 환불액</dt><dd><%= nf.format(sell.refund) %>원<%= sell.unallocated>0?" · 복수 상품 주문 환불은 상품별 금액 미분리":"" %></dd>
                                    <dt>현재 취급 상태</dt><dd><%= sell.carried==null?"미취급":sell.carried?"취급 중":"취급 종료" %></dd>
                                    <dt>현재 매장 재고</dt><dd><%= sell.stock==null ? "해당 없음" : nf.format(sell.stock)+"개" %></dd>
                                </dl>
                                <div class="ops-line" data-product-trend="<%= ProductView.url(request.getContextPath(),"/app/store-manager/performance/product-trend",
                                    Map.of("product",sell.id,"period",managerPeriod.preset,"start",managerPeriod.first.toString(),"end",managerPeriod.last.toString(),"demo",demoValue)) %>" data-demo="<%= demo %>">
                                    <p class="ops-chart-tip" aria-live="polite">기간별 판매 추이 준비 중</p>
                                    <canvas aria-label="이 상품의 기간별 순매출" role="img" hidden></canvas>
                                </div>
                                <a class="button secondary" href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/inventory",Map.of("selectedProductId",sell.id)) %>">매장 재고 보기</a>
                                <a class="button secondary" href="<%= ProductView.url(request.getContextPath(),"/app/store-manager/assortment",Map.of("q",sell.id)) %>">취급 상품 관리</a>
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
            <% PickupDurations timing=(PickupDurations)request.getAttribute("pickupDurations"); Long periodCompleted=(Long)request.getAttribute("periodCompleted"); %>
            <section class="admin-panel ops-panel">
                <h2>실제 처리 시각으로 본 픽업</h2>
                <dl class="ops-values">
                    <dt>기간 내 수령 완료</dt><dd><%= periodCompleted==null?"시각 저장 준비 중":nf.format(periodCompleted)+"건" %></dd>
                    <dt>평균 준비 소요 시간</dt><dd><%= timing==null?"시각 저장 준비 중":elapsed(timing.preparedSeconds,timing.preparedSamples) %></dd>
                    <dt>평균 수령 대기 시간</dt><dd><%= timing==null?"시각 저장 준비 중":elapsed(timing.waitingSeconds,timing.waitingSamples) %></dd>
                </dl>
                <p class="ops-muted">주문 상태 비율의 분모는 기간 내 접수된 픽업 주문입니다. 처리 시간은 기간 내 기록된 결제 승인 → 준비, 준비 → 수령의 간격입니다. 시각이 빠진 주문은 평균에서 제외합니다.</p>
            </section>
            <div class="ops-grid">
                <section class="admin-panel ops-panel">
                    <h2>접수 주문의 상태 분포</h2>
                    <ul class="ops-bars ops-channel-bars">
                    <% String[] statusLabels={"수령 완료","취소","환불","그 외"};
                       long[] statusCounts={result.pickedUp,result.cancelled,result.refunded,
                            Math.max(0,result.orders-result.pickedUp-result.cancelled-result.refunded)};
                       for(int n=0;n<statusLabels.length;n++){ %>
                       <li><span><%= statusLabels[n] %></span><meter max="<%= Math.max(1,result.orders) %>" value="<%= statusCounts[n] %>"
                           aria-label="<%= statusLabels[n] %>"></meter><strong><%= nf.format(statusCounts[n]) %>건</strong></li>
                    <% } %>
                    </ul>
                </section>
                <% String[] days={"월","화","수","목","금","토","일"};
                   for(String[] chart:new String[][]{{"orderTrend",managerPeriod.hourly()?"시간별 주문 추이":"날짜별 주문 추이"},{"orderHours","시간대별 주문"},{"orderWeekdays","요일별 주문"}}){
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
                <% String[] titles={"현재 취급","정상 재고","재고 부족","품절","입고","파손"};
                   long[] totals={stock.kinds,stock.kinds-stock.low-stock.soldOut,stock.low,stock.soldOut,
                           (Long)request.getAttribute("receivedStock"),(Long)request.getAttribute("damagedStock")};
                   for(int n=0;n<titles.length;n++){ %>
                    <div class="admin-stat"><span class="store-card-label"><%= titles[n] %></span><span class="store-card-value"><strong><%= nf.format(totals[n]) %></strong><span><%= n<4 ? "종" : "개" %></span></span></div>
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
