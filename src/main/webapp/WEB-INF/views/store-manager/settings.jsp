<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ page import="daiso.product.dao.StoreManagerSettingsDAO,daiso.product.dao.StoreManagerSettingsDAO.Profile,daiso.product.dao.StoreManagerSettingsDAO.Hours,java.util.Map" %>
<%!
    private String stateOptions(String state) {
        StringBuilder h = new StringBuilder();
        for (String[] o : new String[][]{{"UNKNOWN","미등록"},{"OPEN","운영"},{"CLOSED","휴무"}}) {
            h.append("<option value=\"").append(o[0]).append("\"");
            if (o[0].equals(state)) h.append(" selected");
            h.append(">").append(o[1]).append("</option>");
        }
        return h.toString();
    }
%>
<%
    Profile profile=(Profile)request.getAttribute("storeProfile");
    boolean editable=Boolean.TRUE.equals(request.getAttribute("storeSettingsEnabled"));
    String[] days={"월","화","수","목","금","토","일"};
    String[] facilityLabels={"주차","엘리베이터","장애인 접근성","기타 편의시설"};
    Hours empty=new Hours("UNKNOWN","","");
    String csrf=daiso.product.controller.ProductView.escape(request.getAttribute("storeManagerCsrf"));
%>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %></head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">매장 정보 관리</h1>
        <% if(Boolean.TRUE.equals(request.getAttribute("storeSettingsSaved"))){ %>
            <p class="success-message" role="status">매장 운영 정보를 저장했습니다.</p>
        <% } %>
        <div class="ops-grid">
            <section class="admin-panel ops-panel">
                <h2>기본 정보 <small>읽기 전용</small></h2>
                <dl class="ops-values">
                    <dt>매장명</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerName")) %></dd>
                    <dt>매장 ID</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerId")) %></dd>
                    <dt>지역</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerCity")) %></dd>
                    <dt>주소 · 좌표</dt><dd>미등록</dd>
                    <dt>담당 관리자</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerLoginId")) %></dd>
                    <dt>현재 운영 상태(KST)</dt><dd><%= profile.operation() %></dd>
                </dl>
            </section>
            <section class="admin-panel ops-panel">
                <h2>고객 안내 미리보기</h2>
                <p class="ops-muted">저장된 안내를 확인하는 관리자 전용 미리보기입니다.</p>
                <div class="ops-preview">
                    <strong><%= ProductView.escape(request.getAttribute("storeManagerName")) %></strong>
                    <dl class="ops-values">
                        <dt>전화번호</dt><dd><%= profile.phone.isEmpty()?"미등록":ProductView.escape(profile.phone) %></dd>
                        <dt>공지사항</dt><dd><%= profile.announcement.isEmpty()?"미등록":ProductView.escape(profile.announcement) %></dd>
                        <dt>픽업 고객 안내</dt><dd><%= profile.pickupNote.isEmpty()?"미등록":ProductView.escape(profile.pickupNote) %></dd>
                        <dt>매장 이용 안내</dt><dd><%= profile.customerNote.isEmpty()?"미등록":ProductView.escape(profile.customerNote) %></dd>
                    </dl>
                </div>
            </section>
        </div>
        <% if(!editable){ %>
            <section class="admin-panel ops-panel"><h2>운영 정보</h2>
                <p class="ops-muted">저장 구조가 준비되지 않아 운영시간·예외 일정·편의시설·고객 안내를 조회하거나 수정할 수 없습니다.</p>
            </section>
        <% } else { %>
            <form method="post" action="<%= storeManagerBase %>settings/save" data-store-settings>
                <input type="hidden" name="csrf" value="<%= csrf %>"><input type="hidden" name="operation" value="PROFILE">
                <div class="ops-grid">
                    <section class="admin-panel ops-panel">
                        <h2>요일별 운영시간</h2>
                        <p class="ops-muted">영업시간은 같은 날의 시각으로 입력합니다. 예외 일정이 정기 시간보다 우선합니다.</p>
                        <div class="ops-settings-bulk">
                            <label>일괄 적용 상태 <select data-bulk-state><%= stateOptions("OPEN") %></select></label>
                            <label>시작 <input type="time" data-bulk-open value="09:00"></label>
                            <label>종료 <input type="time" data-bulk-close value="21:00"></label>
                            <div><button type="button" class="button secondary" data-hours-bulk="selected">선택 적용</button>
                            <button type="button" class="button secondary" data-hours-bulk="all">전체 적용</button></div>
                            <p role="status" class="ops-muted" data-hours-message></p>
                        </div>
                        <div class="ops-settings-hours">
                        <% for(int n=1;n<=7;n++){ Hours hours=profile.weekly.getOrDefault(n,empty); %>
                            <div data-weekday>
                                <label><input type="checkbox" data-day-selected> <%= days[n-1] %>요일</label>
                                <select name="day<%= n %>State" aria-label="<%= days[n-1] %>요일 상태" data-day-state><%= stateOptions(hours.status) %></select>
                                <input type="time" name="day<%= n %>Open" aria-label="<%= days[n-1] %>요일 시작" data-day-open value="<%= hours.opens %>">
                                <input type="time" name="day<%= n %>Close" aria-label="<%= days[n-1] %>요일 종료" data-day-close value="<%= hours.closes %>">
                            </div>
                        <% } %>
                        </div>
                    </section>
                    <section class="admin-panel ops-panel">
                        <h2>대표 연락처 및 편의시설</h2>
                        <label class="field">대표 전화번호<input type="tel" name="phone" maxlength="30" value="<%= ProductView.escape(profile.phone) %>"></label>
                        <div class="ops-grid">
                        <% for(int i=0;i<facilityLabels.length;i++){
                            String key=StoreManagerSettingsDAO.FACILITIES.get(i);
                            String value=profile.facilities.getOrDefault(key,"UNKNOWN");
                        %>
                            <label class="field"><%= facilityLabels[i] %>
                                <select name="<%= key %>">
                                    <option value="UNKNOWN" <%= "UNKNOWN".equals(value)?"selected":"" %>>미등록</option>
                                    <option value="YES" <%= "YES".equals(value)?"selected":"" %>>있음</option>
                                    <option value="NO" <%= "NO".equals(value)?"selected":"" %>>없음</option>
                                </select>
                            </label>
                        <% } %>
                        </div>
                        <h2>고객 공지 및 픽업 안내</h2>
                        <label class="field">공지사항<textarea name="announcement" rows="2" maxlength="500"><%= ProductView.escape(profile.announcement) %></textarea></label>
                        <label class="field">픽업 고객 안내<textarea name="pickupNote" rows="2" maxlength="500"><%= ProductView.escape(profile.pickupNote) %></textarea></label>
                        <label class="field">매장 이용 안내<textarea name="customerNote" rows="2" maxlength="500"><%= ProductView.escape(profile.customerNote) %></textarea></label>
                    </section>
                </div>
                <p><button class="button primary" type="submit">운영 정보 저장</button></p>
            </form>
            <div class="ops-grid">
                <section class="admin-panel ops-panel">
                    <h2>휴무일 및 예외 운영시간</h2>
                    <form method="post" action="<%= storeManagerBase %>settings/save">
                        <input type="hidden" name="csrf" value="<%= csrf %>">
                        <div class="ops-settings-special">
                            <label>적용일 <input type="date" name="specialDate" required></label>
                            <label>상태 <select name="specialState"><%= stateOptions("CLOSED") %></select></label>
                            <label>시작 <input type="time" name="specialOpen"></label>
                            <label>종료 <input type="time" name="specialClose"></label>
                        </div>
                        <button name="operation" value="SPECIAL_SAVE" class="button secondary">예외 일정 등록</button>
                    </form>
                    <% for(Map.Entry<String,Hours> entry:profile.exceptions.entrySet()){ Hours hours=entry.getValue(); %>
                        <form method="post" action="<%= storeManagerBase %>settings/save" class="ops-special-record">
                            <input type="hidden" name="csrf" value="<%= csrf %>"><input type="hidden" name="specialDate" value="<%= entry.getKey() %>">
                            <div class="ops-settings-special">
                                <strong><%= entry.getKey() %></strong>
                                <select name="specialState" aria-label="예외 운영 상태"><%= stateOptions(hours.status) %></select>
                                <input type="time" name="specialOpen" aria-label="예외 시작" value="<%= hours.opens %>">
                                <input type="time" name="specialClose" aria-label="예외 종료" value="<%= hours.closes %>">
                            </div>
                            <button name="operation" value="SPECIAL_SAVE" class="button secondary">수정</button>
                            <button name="operation" value="SPECIAL_DELETE" class="button secondary">삭제</button>
                        </form>
                    <% } %>
                </section>
                <section class="admin-panel ops-panel">
                    <h2>최근 정보 변경 이력</h2>
                    <% if(profile.history.isEmpty()){ %><p class="ops-muted">기록된 변경이 없습니다.</p><% } %>
                    <% for(String[] item:profile.history){ %>
                        <details class="ops-special-record">
                            <summary><%= ProductView.escape(item[2]) %> · <%= ProductView.escape(item[0]) %> ·
                                <%= "PROFILE".equals(item[1])?"운영 정보": "SPECIAL_SAVE".equals(item[1])?"예외 일정 저장":"예외 일정 삭제" %></summary>
                            <dl class="ops-values"><dt>변경 전</dt><dd><%= ProductView.escape(item[3]) %></dd>
                                <dt>변경 후</dt><dd><%= ProductView.escape(item[4]) %></dd></dl>
                        </details>
                    <% } %>
                </section>
            </div>
        <% } %>
    </main>
    </div>
</body>
</html>
