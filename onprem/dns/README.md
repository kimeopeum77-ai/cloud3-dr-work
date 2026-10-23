# 분할 DNS(3차 D-5) — 산 도메인 `nube.it.kr`

같은 이름을 안에서는 사설 주소로, 밖(Route 53 공개 영역)에서는 평소 최소 레코드 · 재해 때 복구 사이트로 답한다.
edge-a(1차 bind9)에서 박승훈이. edge-b 는 2차와 같이 영역 전송으로 받는다.

1. 영역 파일 두 개를 `test.internal` 영역 파일과 같은 폴더에 둔다(`named-checkconf -p | grep -B2 -A8 'view "internal"'` 로 자리 확인):
   `db.nube.it.kr.internal`(내부 뷰 → 관리 VIP 192.168.40.10), `db.nube.it.kr.backbone`(백본 뷰 → rt-dmz 백본 주소 192.168.31.127 — 2026-10-23 백본 33.0/24 → 31.0/24)
2. `named.conf` 의 두 뷰에 `named.conf.snippet` 의 zone 한 덩어리씩(뷰마다 file 만 다르다). edge-b 는 type slave 로 같은 이름.
3. `named-checkconf && named-checkzone nube.it.kr <파일>` 뒤 `rndc reload`.
4. 확인: `dig +short @192.168.40.12 keycloak.nube.it.kr` → `192.168.40.10`

## 백본 대역을 옮길 때(2026-10-23 33.0/24 → 31.0/24)

edge-a 의 bind 설정은 이 저장소 밖(2차에 손으로 만든 것)이라 함께 바꾼다. 하나라도 빠지면 관리자 PC 의 질의가 어느 뷰에도 들지 않아 `REFUSED` 가 난다.

```bash
# edge-a — 무엇을 바꿔야 하는지 먼저 본다
grep -rn '192.168.33' /etc/named.conf /etc/named/ /var/named/ 2>/dev/null
# 1. named.conf: backbone 뷰의 match-clients(또는 acl)  192.168.33.0/24 → 192.168.31.0/24
# 2. test.internal · nube.it.kr 백본 영역 파일: A 192.168.33.234 → 192.168.31.127, SOA 일련번호 올리기
named-checkconf && named-checkzone test.internal <test.internal 백본 영역 파일> && rndc reload
# edge-b: named.conf 의 같은 match-clients 만 바꾸고 rndc reload(영역은 전송으로 받는다)
```

확인(관리자 PC): `nslookup gitea.test.internal 192.168.31.127` → `192.168.31.127`
