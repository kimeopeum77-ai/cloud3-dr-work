# 낮음(low) 지적 판단표 — 2026-10-09 클라우드 세션

대상: `review/cards_round1.jsonl` · `review/cards_round2.jsonl` · `review/files_round1.jsonl` 의 severity `low` 85건(같은 내용이 여러 회차에 겹쳐 있어 묶어서 판단).
기준: CLOUD_TASK.md 의 '반영' 기준과 같다 — 파일을 열어 지적이 지금도 맞는지 보고, **분명히 맞는 것만** 고친다. '기각' 목록 · '결정 대기'와 겹치는 것은 손대지 않는다.

판단: **반영**(이번에 고침) · **이미**(지금 파일에는 이미 고쳐져 있음) · **기각**(지적이 맞지 않거나 이미 다른 곳이 다룸) · **보류**(맞을 수 있으나 실제 확인 · 설계 결정이 필요)

| 번호(회차) | 카드 · 파일 | 지적 | 판단 | 근거 · 고친 곳 |
|---|---|---|---|---|
| 2(1) · 42(2) | 가이드 D-1 | 제목에 rt-dmz 빠짐 | 반영 | 제목을 '(rt-dmz · edge-a · edge-b · gw)' 로 |
| 3(1) · 25(1) | 가이드 D-2 · A-7 | `DUMP_BUCKET` · `DR_ACCOUNT` 자리표시자 없음 | 이미 | 가이드에 그 이름이 더 없다 |
| 4(1) | 가이드 D-14 ① | `docker compose exec` 앞에 cd 없음 | 기각 | '2차 DMZ편 8.1.5 의 절차를 그대로' 하라고 되어 있어 그 절차의 폴더에서 친다 |
| 5(1) | 가이드 B-15 확인 | HEAD 응답만 봐서 체크섬을 확인 못 함 | 반영 | 확인에 `curl -fsS … \| sha256sum` 을 4.9 반입 기록과 대조하는 문장 추가 |
| 6(1) · 44(2) | `dr/terraform/backup/outputs.tf` | `restore-read` 역할 ARN 출력 없음 | 반영 | `output "restore_read_role_arn"`(`one(...[*].arn)`) 추가 |
| 7(1) | 가이드 B-4 | db-b 시계가 어긋나면 SigV4 실패 | 보류 | 사실(db-b 는 edge NTP 에 닿지 않음)은 맞으나 시간 원본을 정하는 것은 이 카드 범위 밖 — A-3 DNS 기각과 같은 'NTP 닿지 않음' 문제로 따로 정한다 |
| 8(1) | 가이드 D-3 완료 기준 | 기본 `-lock-timeout` 0s | 이미 | 완료 기준이 '잠금 오류로 멈추고(`-lock-timeout=5m` 이면 기다린다)' 로 되어 있다 |
| 9(1) | dr/terraform/README.md | `~/dr-tfvars` 가 없으면 cp 실패 | 이미 | `mkdir -p ~/dr-tfvars` 가 있다 |
| 10(1) | backup/main.tf 경보 | `PutBucketLifecycle` 이름 | 이미 | 두 이름 모두 있다 |
| 1 · 11 · 17 · 28(1) | 가이드 A-1 · E-2 · D-5 · E-3 | zsh 에서 `#` 주석 · `[db-b]` 글롭 | 기각 | 가이드 1.4 '셸이 zsh 일 때 — 먼저 bash' 가 다룬다(facts.md 와 같음) |
| 12(1) | 가이드 B-5 선행 | Argo CD(C-3) 전제인데 선행이 C-2 뿐 | 반영 | 선행을 'C-2 · C-3' 으로 |
| 13(1) · 76(파일) | `onprem/gitops/compweb-secrets/secret-generator.yaml` | 주석의 Secret 이름 `keycloak-db` | 반영 | `compweb-secret` 으로 |
| 14(1) · 46(2) | sec-1 `argocd.yaml` 주석 | 설치 단계 C-3 ↔ 카드 C-2 | 반영 | C-2 카드가 이 파일을 놓으므로 주석을 'C-2 에서 놓는다' 로 |
| 15(1) · 47(2) | 가이드 C-3 ③ | `bootstrap/root.yaml` 상대 경로의 폴더 없음 | 반영 | 명령 앞에 `cd <gitops 사본>` 줄 추가 |
| 48(2) | 가이드 C-3 ② | `itam-k3s.yaml` 저장 경로 없음 | 반영 | 'sec-1 의 `~<관리자>/itam-k3s.yaml` 로 가져와(`chmod 600`)' |
| 16(1) | 가이드 D-4 파일 | '나머지는 D-2 ① 과 같은 PR' ↔ 파일 주석 출처 · 절차 2 | 반영 | 다섯 줄은 이 카드가 한 PR 로 넣고, 나머지 넷은 다른 카드가 쓰는 통신이라고 고침 |
| 49(2) | 가이드 D-4 절차 2 | `/tmp/netseg-common.nft` 를 만드는 단계 없음 | 반영 | '합친 공통 파일을 rt-mon 의 `/tmp/netseg-common.nft` 로 복사해' 추가 |
| 18(1) | 가이드 B-6 | edge `kc-logout.js` 명령 없음 | 반영 | 반영 표 17번으로 고침 |
| 19(1) | 가이드 A-4 ③ | `patronictl reload` 를 호스트에서 | 이미 | `docker exec postgres patronictl -c … reload pg-cluster --force` 로 되어 있다 |
| 20(1) | 가이드 B-9 파일 | '계정 관리자는 관리만' ↔ 키 정책 `kms:*` | 반영 | 문구를 '계정에 위임(`kms:*` — IAM 정책이 정한다), `kms-key-admin` 은 관리 동작만' 으로. 정책은 그대로(2차 중간 지적은 반영 목록 밖) |
| 53(2) | dr-base `kms-key-admin` | 역할 권한 없음 | 반영 | 반영 표 7번으로 고침 |
| 21(1) · 31(1) · 32(1) | 가이드 B-9 · D-8 · C-4 확인 | `--region` 없음 | 기각 | 가이드 4.2 의 `dr` · `dr-read` · `bk` 프로필에 `region = ap-northeast-2` 가 있다 |
| 22(1) | `onprem/ci/release.yml` | cosign 받은 이름 ↔ 저장 이름, `--ignore-missing` 으로 검사가 조용히 빠질 수 있음 | 보류 | `tools-sha256/1/SHA256SUMS` 를 어떤 이름으로 쓰는지 문서에 없다 — 실제 파일을 보고 정한다 |
| 23(1) · 54(2) · 85(파일) | sec-1 `stacks/runner/config.yaml` | '빌드 작업만 소켓' 주석이 틀림 | 반영 | 주석만 '라벨을 가리지 않아 ci 작업에도 붙는다' 로. 러너를 나누는 구성 변경은 하지 않음 |
| 77(파일) | 같은 파일 | build 이미지에 docker CLI · node 없음 | 기각 | release.yml 이 docker CLI 를 Gitea generic 에서 받고, JS 액션(`uses:`)을 쓰지 않는다(소스는 API 로 받음) |
| 24(1) | 가이드 B-8 ② | 대상이 Gitea 뿐이라 함 ↔ 파일은 ECR 도 | 반영 | '`gitea.test.internal/*` 와 ECR `*.dkr.ecr.ap-northeast-2.amazonaws.com/*`' |
| 56(2) | `onprem/gitops/policies/verify-images.yaml` | Deny 로 바꾸는 시점이 카드와 반대 | 반영 | 주석을 'PolicyReport 확인 → [Deny] → B-8 확인' 순서로 |
| 26(1) · 57(2) | 가이드 A-8 | '공식 이미지' ↔ 명령은 `postgres-ko:18` | 반영 | 표 · 본문을 'db-b 의 `postgres-ko:18` 이미지' 로, sleep 주석은 '공식 postgres 이미지 기반' |
| 27(1) | backup/main.tf 수명 주기 주석 | Object Lock 은 규칙을 지키지 않음 | 반영 | 주석을 '규칙은 바꾸거나 지울 수 있어 변경 시도 경보(C-8)가 본다' 로 |
| 29(1) | 가이드 A-6 | 프로필 `drs-install` ↔ 역할 `drs-agent-install` | 기각 | 프로필 이름과 역할 이름은 다르다 — db-b `/root/.aws/config` 의 `[profile drs-install]` 이 `role/drs-agent-install` 을 맡는다(파일과 맞음) |
| 30(1) · 59(2) | 가이드 D-8 확인 | `LoadBalancers[]` 는 목록 → `["active"]` | 반영 | `LoadBalancers[0].State.Code --output text`, 기대 결과 `active` |
| 33(1) | bootstrap-dr migrate | 백엔드 프로필 없음 | 이미 | README 가 `-migrate-state -backend-config="profile=dr"` |
| 34(1) · 61(2) | 가이드 A-9 머리 | 프로필 `dr` 하나라고 적음 | 반영 | '읽기는 `dr-read` · 바꾸기는 `dr`' |
| 60(2) | 가이드 A-9 확인 | start-recovery 직후 인스턴스가 아직 없음 | 반영 | `start-recovery` 의 `job.jobID` 를 받아 `describe-jobs` 가 `COMPLETED` 인 뒤에 조회 |
| 35(1) · 62(2) | `promote.yml` ① 루프 | 스택 목록에 etcd | 반영 | 루프에서 etcd 를 빼고 '위의 systemd 작업이 맡는다' 주석(etcd 스택 폴더가 없어 원래도 건너뛰던 항목이라 동작은 같다) |
| 63(2) | `promote.yml` ⑤ 이름 | db-backup.timer 가 '그대로 돈다' | 기각 | A-7 '먼저 볼 것' 이 2차 8.9(db_backup.sh · db-backup.timer)를 전제로 두었다 — '2차 8.9 백업 적용' 은 결정 대기 |
| 81 · 82(파일) | `rclone.conf` · `maria.compose.yml` · `pg.compose.yml` 주석 | db_backup.sh 가 없다 | 기각 | 위와 같다(결정 대기) |
| 36(1) | 가이드 A-11 5단계 | 세션 비우기의 DB 미지정 | 이미 | `psql … -d appdb -c 'TRUNCATE session;'` 로 되어 있다 |
| 64(2) | 가이드 A-11 `q()` | `<root>` 자리표시자가 bash 리다이렉션 | 기각 | 가이드 전체가 `<…>` 를 바꿔 넣을 자리로 쓴다(1.4) — A-4 ④ 도 같은 꼴 |
| 37(1) | Packer vmware NVMe BIOS | EFI 필요 | 기각 | CLOUD_TASK 기각 목록(실제 확인) |
| 38(1) | 가이드 D-9 파일 | 사설 영역도 변수라고 함 ↔ 늘 만듦 | 반영 | '공개 이름 전환 · WAF 가 변수 하나씩(사설 영역은 늘 만든다)' |
| 66(2) | 가이드 D-9 표 | `allowed_cidrs` 재해 값 ↔ 파일 설명 | 반영 | `allowed_cidrs` 는 '사용자 접속 대역(D-11)', `admin_cidrs` 줄을 더해 'D-10 대체 접속 대역 표' |
| 39(1) · 67(2) | 가이드 D-10 | ALB 이름 명령에 `--profile` 없음 | 반영 | `--profile dr-read … --output text` |
| 40(1) · 68(2) | 가이드 A-15 파일 | `root/.aws/config` 상대 경로 | 반영 | `/root/.aws/config`(A-7 의 파일 목록은 `onprem/infra/files/db-b/root/` 기준이라 그대로) |
| 41(1) | 가이드 D-12 | `running` 만 거름 | 이미 | `pending,running,stopping,stopped` 로 되어 있다 |
| 43(2) | 가이드 B-3 표 | '신뢰 앵커 ARN → B-4' ↔ 앵커는 B-4 가 만듦 | 반영 | '`ca.crt` → B-4(신뢰 앵커 생성)' |
| 45(2) | backup/main.tf `restore_read` | `ListBucket` 접두사 조건 없음 | 반영 | `dump_put` 과 같은 `s3:prefix` `["db/*", "db/"]` 조건 |
| 50(2) | 가이드 D-5 ③ | '앱 9개' ↔ 목록 10개 | 기각 | edge 파일의 앱 server 블록은 실제로 9개(argocd 없음) — argocd 노출은 결정 대기 |
| 51(2) · 84(파일) | 가이드 D-5 · `onprem/README.md` | 도메인 '구매 예정' | 반영 | facts.md 대로 '가비아에서 구매 · Route 53 NS 위임 완료' |
| 52(2) | 가이드 A-3 | known_hosts 안내가 ⑥ 의 `ssh db-b` 뒤에 있음 | 반영 | ⑤ 끝에 '⑥ 전에 지문 대조 · `ssh-keygen -R 192.168.50.22`' 안내 추가 |
| 55(2) | `release.yml` | 절 번호 4.8 · 4.9 섞임 | 기각 | 4.8 은 반입 절차(어디서 받나), 4.9 는 반입 기록(판 · 체크섬) — 서로 다른 것을 가리킨다 |
| 58(2) | 가이드 C-6 '왜' | 덤프 도착을 Grafana 에서 본다 ↔ 절차 3 | 반영 | '왜' 에서 덤프 도착을 빼고 A-7 `cryptcheck` · C-8 로 본다고 |
| 65(2) | 가이드 B-10 ④ | 풀어낸 값을 '바로 넣는다' — rclone 은 obscure 값 | 반영 | '(A-7 — `rclone obscure` 한 값으로)' |
| 69(파일) | backup · bootstrap-dr · dr-base `example.tfvars` | `alert_email = "팀 공용 주소"` 가 자리표시자 꼴이 아님 | 반영 | 세 파일 모두 `"<팀 공용 주소>"` |
| 70(파일) | site/backend.tf | backend profile 없음 | 기각 | CLOUD_TASK 기각 목록(README 가 -backend-config 로 준다) |
| 73(파일) | site/example.tfvars | `dr-read` 프로필 | 기각 | 가이드 4.2 에 `dr-read` 프로필이 있다(기각 목록 '`dr` 프로필' 과 같은 이유) |
| 74(파일) | dr/terraform/README.md | 저장소 변수 `EKS_ADMIN_ARNS` 없음 | 반영 | 저장소 변수 목록에 `EKS_ADMIN_ARNS`(JSON 목록) 추가 |
| 75(파일) | Packer file 프로비저너 | 끝 `/` 없음 | 반영 | 반영 표 3번으로 고침 |
| 71(파일) | site/main.tf EKS 공개 API | GitHub 호스트 러너(`ubuntu-latest`)가 `admin_cidrs` 밖이라 site-apps 의 kubectl · helm 이 막힘 | 보류 → PR #2 | **맞다** — 워크플로가 `runs-on: ubuntu-latest` 다. 자체 러너 · 러너 주소 허용 · 적용 방식 중 무엇으로 할지는 설계 결정이라 고치지 않음 — 표준 권고대로 kimeopeum77-ai/cloud3-dr-work#2(초안)에서 고침 |
| 72(파일) | site/main.tf `admin_allow` 규칙 | ALB 규칙 조건 값 5개 제한 — `admin_cidrs` 4개 이상이면 실패 | 보류 → PR #2 | **맞다** — host 1 + path 1 + source_ip N. D-10 표는 사람마다 `/32` 하나라 5명이면 7개로 넘친다. 규칙을 대역별로 나누는 구조 변경이라 고치지 않음(검증만 넣으면 재해 때 표를 다 못 넣는다) — 표준 권고대로 kimeopeum77-ai/cloud3-dr-work#2(초안)에서 고침 |
| 78 · 79(파일) | sec-1 · itam-node `kyverno.yaml` | `test.image.registry: ghcr.io` 로 busybox 경로가 틀어짐 | 기각 | 차트 3.9.1 의 test 이미지 기본값이 이미 `ghcr.io/kyverno/readiness-checker`(busybox 아님) — 덮어쓰기는 기본값과 같고 `latest` · `v1.19.1` 모두 ghcr.io 에 있다. `helm test` 에만 쓰인다(reportsServer 꺼짐) |
| 80(파일) | itam-node k3s `config.yaml` | `tls-san` 에 서비스 주소 없음 | 기각 | 허브는 `https://192.168.10.21:6443` 으로 붙는다(C-3 ② · 통신 70) — SAN 에 있다 |
| 83(파일) | gw `squid.conf` | `pid_filename /run/squid/squid.pid` 디렉터리 | 기각 | 고정한 ubuntu/squid 이미지 층에 `/run/squid`(proxy:proxy 0755, 패키지 tmpfiles)가 들어 있고 compose 는 `/run` 에 tmpfs 를 붙이지 않는다 — pid 파일을 쓸 수 있다 |

## 건수

| 판단 | 건(묶음 기준, 모두 63묶음 · 원본 85건) |
|---|---|
| 반영 | 35 (반영 표 3 · 7 · 17 번과 겹치는 3건 포함) |
| 이미 | 8 |
| 기각 | 16 |
| 보류 | 4 (그중 2건은 PR #2 에서 고침) |

보류 중 **71 · 72 는 지적이 맞아** 표준 권고대로 kimeopeum77-ai/cloud3-dr-work#2(초안)에서 고쳤다. 78 · 79 · 83 은 공개 자료(차트 소스 · 이미지 층)로 확인해 기각으로 바꿨다.
