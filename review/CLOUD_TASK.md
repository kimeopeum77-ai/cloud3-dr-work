# 클라우드 세션 작업 지시 — 남은 중간 · 낮음 지적 반영 (2026-10-09)

판단은 로컬에서 끝났다. 아래 '반영' 목록만 고치고, '기각'은 손대지 않는다. 각 항목은 파일을 열어 지적이 여전히 맞는지 한 번 확인한 뒤 고친다(이미 고쳐져 있으면 건너뜀).
원본 지적은 review/cards_round2.jsonl · review/files_round1.jsonl. 실제 환경 사실은 review/facts.md.

## 반영
| # | 위치 | 고칠 것 |
|---|---|---|
| 1 | onprem/.../db-b/root/etc/systemd/system/db-dump-dr.service · db-dump-aws.service | `Environment=AWS_CONFIG_FILE=/root/.aws/config` 더하기(시스템 서비스에는 HOME 이 없어 프로필을 못 찾음) |
| 2 | onprem/.../db-b/root/opt/dr-promote/promote.yml ⑤ | 유닛이 없는 서버(골든 이미지 새 DB 서버)에서도 멈추지 않게 `failed_when: false` 와 설명 주석 |
| 3 | dr/packer/golden-db.pkr.hcl file 프로비저너 | source 디렉터리 끝에 `/` 를 붙여 /tmp/dr-promote 안에 한 겹으로(중첩 방지), 뒤의 mv 와 맞는지 확인 |
| 4 | 가이드 B-10 ⑤ · 확인 | rclone crypt 는 password2(salt) 도 필요 — `rclone_salt` 도 꺼내 넣기 |
| 5 | 가이드 B-8 ① | `cosign copy` 앞에 ECR 로그인: `cosign login <ECR> -u AWS -p "$(aws ecr get-login-password --region ap-northeast-2 --profile dr)"` |
| 6 | onprem/.../gw/stacks/egress-proxy/allow/grafana.txt | `rolesanywhere.ap-northeast-2.amazonaws.com` 추가(Grafana 도 Roles Anywhere) |
| 7 | dr/terraform/dr-base/main.tf kms-key-admin 역할 | 키 관리(Describe · Enable · Disable · ScheduleKeyDeletion · CancelKeyDeletion · PutKeyPolicy · TagResource) 인라인 정책 — 사용(Encrypt/Decrypt)은 넣지 않음. terraform validate · test 통과 확인 |
| 8 | onprem/infra/files/sec-1/root/var/lib/rancher/k3s/server/manifests/argocd.yaml | Argo CD 가 Application 건강 상태를 평가하도록 `resource.customizations.health.argoproj.io_Application` (Argo CD 공식 문서의 Lua) — 앱의 앱 웨이브 순서 보장 |
| 9 | 가이드 A-4 | 인증서 경로는 호스트에서 `/var/lib/docker/volumes/postgres_data/_data/18/docker/`(컨테이너 안 `/var/lib/postgresql/18/docker`) |
| 10 | 가이드 D-6 | '관리자도 못 지움'은 COMPLIANCE 때 — 거버넌스(GOVERNANCE)에서는 `--bypass-governance-retention` 으로 지울 수 있다고 정확히 |
| 11 | 가이드 D-8 · dr/terraform/README.md | 읽기 전용 plan 은 `-lock=false`, 선행에 D-5 · B-9(dr-base) 추가 |
| 12 | dr/terraform/README.md '처음 한 번' | dr-base 적용 앞에 `aws drs initialize-service --profile dr --region ap-northeast-2` |
| 13 | 가이드 D-3 확인 | site 루트 init 에 `-backend-config="profile=dr"` |
| 14 | 가이드 A-11 p() | `-d appdb`(트리거 · 함수 · 확장은 DB 마다) — DB 마다 돌리도록 |
| 15 | 가이드 C-5 | 비밀 값 앱 상태 '`OutOfSync` 또는 `Unknown`(SOPS 키가 없어 만들지 못함)' |
| 16 | 가이드 A-9 시험 인스턴스 찾기 | 원본 서버(db-b 의 sourceServerID)로도 거르기 |
| 17 | 가이드 B-6 | edge 의 kc-logout.js 를 바꾸는 명령이 없음 — 있는 파일(onprem/infra/files/edge-*/...)과 맞춰 명령 추가 |
| 18 | 낮음 지적(review/*_round*.jsonl 의 low) | 위와 같은 기준으로 판단해 분명히 맞는 것만. 판단표를 review/triage_low.md 에 |

## 기각 — 손대지 않음
edge 프록시 출발지 .11/.13(머신 주소가 맞음) · A-3 DNS .40.12(닿지 않는 것은 NTP) · `dr` 프로필(가이드 4.2 에 있음) · backend profile(README 가 -backend-config 로 줌) · kustomize 이미지 이름 compweb · 백채널 허용 .20.11(k3s SNAT) · Kyverno ImageValidatingPolicy 판(3.9.1 CRD 확인) · Packer 9.7 mirrorlist(실제 db-b 에서 동작) · lego 와일드카드 파일 이름(5.5.2 --cert.name) · VMware NVMe BIOS(실제 확인) · 워크플로 plan 잠금(이미 -lock=false) · M30 web 4180(점검 웹 /healthz 있음 — oauth2-proxy 아님)
결정 대기(고치지 않음): argocd.nube.it.kr 노출 여부 · A-2 시험 VM · 2차 8.9 백업 적용

## 규칙
- 실제 서버 · AWS 에 닿는 명령 금지. Terraform 은 validate · test(가짜 공급자)만.
- 모든 글 한국어. 새 브랜치 `triage-medium-low` 에 커밋 · push, main 으로 PR. main 에 직접 push 금지.
- 끝에 반영 · 건너뜀 · 기각 건수와 PR 주소를 보고.
