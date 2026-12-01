<%@ page session="false" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<html lang="ko">
<head>
    <meta charset="UTF-8">
    <title>결제 인증 완료</title>
</head>
<body>
    <p>인증이 끝났습니다. 주문서에서 결제를 마무리하고 있어요.</p>
    <script>
        const params = new URLSearchParams(window.location.search);
        window.parent.postMessage({
            type: 'daisomall:kakao-authenticated',
            orderNo: params.get('orderNo'),
            pgToken: params.get('pg_token')
        }, window.location.origin);
    </script>
</body>
</html>