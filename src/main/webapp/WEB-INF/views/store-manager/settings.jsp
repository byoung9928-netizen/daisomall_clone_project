<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<!DOCTYPE html>
<html lang="ko">
<head><%@ include file="operations-head.jspf" %></head>
<body class="admin-body store-manager-body">
    <%@ include file="layout.jspf" %>
    <main class="admin-content store-operations" id="store-manager-content" tabindex="-1">
        <h1 class="page-title">매장 정보 관리</h1>
        <p class="ops-muted">현재 배정된 매장 정보의 등록 상태를 확인합니다.</p>
        <div class="ops-grid">
            <section class="admin-panel ops-panel">
                <h2>기본 정보</h2>
                <dl class="ops-values">
                    <dt>매장명</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerName")) %></dd>
                    <dt>매장 ID</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerId")) %></dd>
                    <dt>지역</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerCity")) %></dd>
                    <dt>주소 · 좌표</dt><dd>미등록</dd>
                    <dt>전화번호</dt><dd>미등록</dd>
                    <dt>현재 영업 상태</dt><dd>운영시간 미등록</dd>
                    <dt>담당 관리자</dt><dd><%= ProductView.escape(request.getAttribute("storeManagerLoginId")) %></dd>
                </dl>
            </section>
            <section class="admin-panel ops-panel">
                <h2>운영시간</h2>
                <dl class="ops-values">
                    <% for(String day:new String[]{"월","화","수","목","금","토","일"}){ %><dt><%= day %>요일</dt><dd>미등록</dd><% } %>
                    <dt>정기 휴무 · 예외 일정</dt><dd>미등록</dd>
                </dl>
            </section>
            <section class="admin-panel ops-panel">
                <h2>편의시설 및 고객 안내</h2>
                <dl class="ops-values">
                    <dt>주차</dt><dd>미등록</dd>
                    <dt>엘리베이터</dt><dd>미등록</dd>
                    <dt>접근성 시설</dt><dd>미등록</dd>
                    <dt>기타 편의시설</dt><dd>미등록</dd>
                    <dt>매장 공지</dt><dd>미등록</dd>
                    <dt>픽업 고객 안내</dt><dd>미등록</dd>
                </dl>
            </section>
            <section class="admin-panel ops-panel">
                <h2>고객 표시 정보 미리보기</h2>
                <div class="ops-preview">
                    <strong><%= ProductView.escape(request.getAttribute("storeManagerName")) %></strong>
                    <p><%= ProductView.escape(request.getAttribute("storeManagerCity")) %></p>
                    <p class="ops-muted">영업시간과 추가 안내가 등록되지 않았습니다.</p>
                </div>
                <p class="ops-muted">현재 DB에는 운영시간·안내 등을 저장할 항목이 없어 이 화면은 조회만 지원합니다.</p>
            </section>
        </div>
    </main>
    </div>
</body>
</html>
