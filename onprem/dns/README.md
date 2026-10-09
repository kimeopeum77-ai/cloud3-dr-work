# 분할 DNS(3차 D-5) — 산 도메인 `nube.it.kr`

같은 이름을 안에서는 사설 주소로, 밖(Route 53 공개 영역)에서는 평소 최소 레코드 · 재해 때 복구 사이트로 답한다.
edge-a(1차 bind9)에서 박승훈이. edge-b 는 2차와 같이 영역 전송으로 받는다.

1. 영역 파일 두 개를 `test.internal` 영역 파일과 같은 폴더에 둔다(`named-checkconf -p | grep -B2 -A8 'view "internal"'` 로 자리 확인):
   `db.nube.it.kr.internal`(내부 뷰 → 관리 VIP 192.168.40.10), `db.nube.it.kr.backbone`(백본 뷰 → 192.168.33.234)
2. `named.conf` 의 두 뷰에 `named.conf.snippet` 의 zone 한 덩어리씩(뷰마다 file 만 다르다). edge-b 는 type slave 로 같은 이름.
3. `named-checkconf && named-checkzone nube.it.kr <파일>` 뒤 `rndc reload`.
4. 확인: `dig +short @192.168.40.12 keycloak.nube.it.kr` → `192.168.40.10`
