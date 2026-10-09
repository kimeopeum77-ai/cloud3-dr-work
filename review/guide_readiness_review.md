# 3차 재해 복구 구축 가이드 — 최종 평가 (2026-10-09)

**물음** 완전 초보(AWS · 쿠버네티스 · Terraform 처음)가 이 문서만으로 ① 원리를 이해하고 ② 실제로 구축까지 할 수 있는가?
**방법** 문서(main `3164226`, 3,063행 · PDF 110쪽)를 네 구간으로 나눠 '처음 보는 신입' 눈으로 끝까지 읽고, 카드가 가리키는 파일(`onprem/` · `dr/`)과 실제 사실(`review/facts.md`)에 대조했다. 보고된 지적 가운데 결론을 좌우하는 9건은 원문에서 다시 확인했다(아래 ★ 표시). 문서는 고치지 않았다.

> **반영(2026-10-09, 같은 PR)** 아래 '막히는 곳' 29건은 이 평가와 같은 브랜치에서 모두 고쳤다. 고친 방향은 각 표의 '고칠 방향' 열 그대로이며, 행 번호는 고치기 전 main `3164226` 기준이다. '헷갈리는 곳' 가운데 차단 담당 통일 · B-9 의 Deny 설명 · `SHA256SUMS` 파일 이름 · 계정 번호 조회(`me-*` 프로필) · A-15 ① 의 `AWS_CONFIG_FILE` 도 함께 고쳤고, 나머지(용어 첫 등장 풀이 · '왜' 칸 없는 카드 25개 · 17장 약어 · 자잘한 불일치)도 다음 PR 에서 모두 고쳤다.

## 한 줄 결론

| 물음 | 판정 | 근거 |
|---|---|---|
| 원리 이해 | **된다** | 2~3장이 절마다 '무엇 · 어떻게 · 왜 · 우리 설계 · 주의'로 고정되어 있고, 2.3 · 3.4 · 3.12 의 '먼저 — 기본' 표가 AWS 초보에게 맞는 발판이다. 용어 첫 등장 풀이가 빠진 곳이 몇 군데 있을 뿐이다 |
| 실제 구축 | **아직 안 된다** | 카드 ↔ 코드 일치도는 높지만, **(1) 1주차 카드가 2~3주차 결과물을 먼저 요구하는 선행 어긋남**, **(2) Terraform 루트를 '적용한다'고만 쓰고 명령 · 프로필 · tfvars 가 카드에 없음**, **(3) 명령 상자에 실행 기계가 없는 곳**이 각 장에 하나 이상 있어, 초보는 4장 점검에서 처음 멈추고 그 뒤로도 단계마다 멈춘다 |

고쳐야 할 양은 많지 않다. 아래 '막히는 곳' 29건 가운데 대부분이 **한두 줄(선행 칸 보강 · 기계 표시 · 명령 한 줄 · 기대 결과)** 로 풀린다. 구조를 바꿀 것은 없다.

## 막히는 곳 — 그대로 두면 초보가 멈춘다

심각한 순. 행 번호는 main `3164226` 기준. ★ 는 원문에서 재확인한 것.

### A. 선행 순서가 어긋난다 (1주차 카드가 뒤 단계 결과물을 쓴다)

| # | 어디 | 무엇 | 고칠 방향 |
|---|---|---|---|
| 1 ★ | 4.2 (L518~536) · 4.5 (L571) | '전원 먼저' 하는 PC 준비가 `dr-read` 역할을 확인하는데, 그 역할은 손두영의 B-2 · bootstrap-dr 뒤에야 생긴다 | 4.2 · 4.5 첫머리에 "B-2 완료 공지 뒤". 그 전엔 `aws --version` 까지만 |
| 2 ★ | 4.2 (L528) ↔ 4.11 (L740) | `dr-read` 프로필에 `<DR 계정>` 번호가 필요한데, 4.11 은 그 번호를 `--profile dr-read` 로 찾는다 — **순환** | `aws sts get-caller-identity --profile me-dr --query Account` 로 |
| 3 ★ | D-3 확인 (L1093) | `site` 루트 plan 을 치는데 선행이 B-2 뿐. `site` 는 dr-base(B-4 · B-9)가 만든 역할 · 공개 영역을 이름으로 찾아 **plan 이 실패**한다. 기대 결과는 "성공" | 확인을 bootstrap-dr 루트로 바꾸거나 선행에 dr-base 적용을 넣고, README 의 `profile=dr-read` + `-lock=false` 와 맞춘다 |
| 4 | B-4 '먼저' (L1057) | `onprem_egress_cidrs` 값을 "D-7 ② 의 checkip 결과"로 — D-7 은 2주차, B-4 는 1주차 | gw 에서 `curl -s https://checkip.amazonaws.com` 을 B-4 에 직접 |
| 5 | B-4 (L1059) ↔ D-6 · B-9 | B-4(1주차)가 "`backup` · `dr-base` 를 적용하면 역할이 생긴다"는데 그 두 루트의 카드(D-6 · B-9)는 2주차 | B-4 선행에 D-6 · B-9 를 넣거나 두 카드를 1주차로 |
| 6 | A-5 (L1313) · B-5 (L1278) · 7장 머리 (L1220) | SOPS 암호화에 쓰는 수신 키는 B-10 ①~④(1주차 첫날) 결과물인데 선행 칸 · 머리글에 B-10 이 없다 | 선행 칸과 7장 머리글에 B-10 ①~④ · C-3 · D-4 추가. 15.1 단계 1 칸에도 "B-10 ①~④" |
| 7 ★ | C-2 완료 기준 (L1264) | sec-1 `argocd.yaml` 은 `sops-age` Secret 을 `optional` 없이 마운트 → C-3 ① 전엔 repo-server 가 뜨지 않는다. 초보는 C-2 에서 파드 대기를 보고 멈춘다 | C-2 확인에 "argocd 는 C-3 ① 뒤 Running" 한 줄 |
| 8 | B-7 (L1745) · B-4 ① (L1057) · D-7 ① (L2029) | `aws drs initialize-service` 가 세 카드에 흩어져 있고, B-7 의 '먼저' 문단은 사실 B-9 내용 | B-9 절차로 옮기고 한 곳만 |

### B. Terraform 적용 명령이 카드에 없다

| # | 어디 | 무엇 | 고칠 방향 |
|---|---|---|---|
| 9 ★ | B-9 (L1710~1729) | **절차 칸 자체가 없다**(왜 · 파일 · 확인 · 완료 기준뿐) | `[관리자 PC] cd dr/terraform/dr-base && terraform init -backend-config="profile=dr" && terraform apply -var-file ~/dr-tfvars/dr-base.tfvars` |
| 10 | D-6 (L1830) · D-7 (L2033) | "`backup` 을 적용한다" — 기계 · 프로필 · tfvars 없음. 명령은 `dr/terraform/README.md` 22~29행에만 | 같은 꼴로 카드에 명령. `~/dr-tfvars/` 만드는 법(README 22~23)도 본문에 |
| 11 | D-6 (L1830) ↔ 4.2 (L520) | "4.2 의 처음 한 번으로 적용" — 4.2 는 손두영 작업인데 카드 담당은 박승훈 | 누가 하는지 한 줄 |

### C. 명령 상자에 실행 기계 · 방법이 없다

| # | 어디 | 무엇 | 고칠 방향 |
|---|---|---|---|
| 12 ★ | A-10 (L2219) | `ansible-playbook … promote.yml` — 기계 표시 없음. L2207 은 "SSM Run Command 로"라는데 `send-command` 상자가 문서 어디에도 없다 | `[AWS: 복구 DB 서버 — A-9 start-session 안]` + `sudo`, 또는 `aws ssm send-command` 한 줄 |
| 13 | B-13 (L2608) | `kubectl -n argocd create secret` — 어느 PC · 어느 kubeconfig 인지 없음. 콜드라 EKS 가 매번 새로 생기므로 C-4 의 `aws eks update-kubeconfig` 가 먼저 | 선행 단계로 명시 |
| 14 | A-13 (L2637) | 정합 스냅숏을 "두 곳(db-a · 복구 서버)"에서 뜨는데 어느 세션인지 없음. L2661 `scp -3` 는 SSM 만 열린 복구 서버에서는 안 된다 | 기계 표시 두 개, 복구 쪽은 A-15 ① 처럼 S3 로 |
| 15 | A-3 ① (L1548~1560) | "Docker CE · AWS CLI · aws_signing_helper · rclone 을 미리 깐다"는데 상자엔 `dnf install` 도 저장소 추가도 반입 경로도 없다. `sed … docker-ce.repo` 는 파일이 없으면 아무 일도 안 한다 | 설치 명령을 상자에(4.8 ④ 경로 포함) |
| 16 | C-7 (L2312) | `packer build -only='vmware-iso.*'` — 1.4 의 [관리자 PC]=WSL 인데 VMware 빌더는 Windows 쪽 | 기계 표시 · packer 반입 여부(4.7) |
| 17 | B-8 (L1794) | `sudo k3s kubectl … run nosig` — sec-1 인지 itam-node 인지 없음. L1791 "PolicyReport 를 본 뒤"도 명령 없음 | `[VM: sec-1]` + `kubectl get policyreport -A` |
| 18 | D-2 ⑥ (L917~927) | `# [rt-data]` 가 1.4 표기(`[VM: rt-data]`)가 아닌 주석. 다음 홉 `192.168.33.234` 가 무엇인지 정의 없음(L1451 도) | 표기 통일, 주소 뜻을 2.1 · 4.11 에 |

### D. 만드는 절차가 어디에도 없다

| # | 어디 | 무엇 | 고칠 방향 |
|---|---|---|---|
| 19 ★ | B-7 (L1751) · B-8 (L1757) | **CI 서명 키**(`CI_COSIGN_KEY` · `ci.pub`)를 만드는 절차가 없다. B-10 ③(L2398)은 릴리스 키만 만든다 | B-7 절차에 `cosign generate-key-pair`(COSIGN_PASSWORD) 와 `ci.pub` 보관 자리 |
| 20 ★ | E-3 (L1916~1937) · C-6 (L1949) · A-7 (L1866) | nfs-srv 의 `/srv/nfs/db-dump` 내보내기 — 세 카드가 서로 미루고 `exports` · `exportfs -ra` 명령은 어디에도 없다 | E-3 절차에 exports 블록 · `exportfs -ra` · 확인 |
| 21 | B-3 ② (L1021~1032) · A-4 ② (L1687) | 서버 인증서(DB 이름 SAN)는 "E 의 clientAuth 를 serverAuth 로 바꾼다"뿐 — CN · SAN 값이 없고 A-4 도 B-3 로 떠넘긴다 | 서버용 완성 상자 하나 |
| 22 | C-6 (L1951~1960) | Grafana 스택에 인증서 · `aws_signing_helper` 를 "붙인다" — `onprem/infra/files/ops-1/` 폴더가 없고 compose 변경점도 없다 | 파일을 만들거나 변경점을 적는다 |
| 23 | D-5 ① (L1436) | 놓는 `root/.aws/config` 가 `aws_signing_helper` · `/etc/pki/rolesanywhere/edge-a.crt` 를 전제하는데 edge 에 반입 · 배치 지시가 없다(B-3 ③ 은 db 쪽만) | 선행 B-3 결과물에 edge 인증서 배치 |
| 24 | 4.1 (L505~514) · A-9 (L2181) | "WSL(Rocky 10.2)", "공식 설치 파일(~/.local/bin)" — WSL 에 Rocky 넣는 법 · 도구별 설치 명령 · PATH 가 없다. `ssm start-session` 에 필요한 session-manager-plugin 도 목록에 없다 | 도구별 명령 상자 + 기대 결과 |
| 25 | 4.4 · 4.8 (L668) | `cd onprem/infra/files/<머신>/root` — 어느 저장소를 어디서 clone 하는지 없음 | 4.4 에 clone 주소 · 명령 |

### E. 확인 명령 · 기대 결과가 틀리거나 없다

| # | 어디 | 무엇 | 고칠 방향 |
|---|---|---|---|
| 26 ★ | E-4 (L2556) · 14.1 (L2879) | "전환 레코드 TTL 60 … `grep -n 'ttl'`" — 실제 `ttl = 60`(site/main.tf L172)은 ACM 검증 레코드. 전환 레코드는 alias 라 TTL 칸이 없다 | "별칭 레코드는 ALB TTL 을 따른다"로 고치고 grep 삭제 |
| 27 ★ | 14.2 #8 (L2907) · C-8 표 (L2337) | "`db-dump-aws.service` … `cryptcheck` 0 차이" — 실제 유닛은 `rclone check --size-only`(넣기 역할은 읽지 못함). cryptcheck 는 nfs 쪽만 | "크기 대조 0 차이"로 |
| 28 | A-10 확인 (L2221) · A-9 확인 (L2175) · D-7 확인 (L2037) · E-1 확인 (L828) | "쓰기가 되는지 본다", "그 시점 이후 행이 없는지 본다", 서브넷 조회 — 명령 또는 기대 결과가 없다 | 접속 한 줄 + 기대 출력 |
| 29 | D-13 R11 (L2812) ↔ R12 · D-12 (L2831) | R11 "복제 재개" 명령(`aws drs start-replication`) 없음. 이어 D-12 가 복제를 **중지** → 14.4 #6(CONTINUOUS)과 충돌 | 재개 명령 추가, R12 에 "훈련 주간이면 중지하지 않는다" |

## 헷갈리는 곳 — 멈추지는 않지만 오해한다

- **용어 첫 등장 풀이 없음**: RPO · RDS(L219), ACM(L184) · EKS Auto Mode · SSM(L452~453), MFA(L271) · CA(L277), Gitea · 러너(L308 · L344 · L607), masquerade(L215 — 끝까지 풀이 없음). 17장 약어에도 Patroni · MaxScale · HAProxy · keepalived · etcd · Kyverno · Argo CD · Pod Identity · Roles Anywhere · Object Lock · cosign · age · Shamir · rclone crypt · CIDR · NFS · CLI 가 빠져 있고, SSM 은 "Session Manager"만 적어 A-10 의 "Run Command"와 다르다.
- **원리 ↔ 카드 불일치**: 3.3(L239)은 "age 로 암호화", A-7 · rclone.conf 는 rclone crypt. B-9(L1718 · L1727)는 "`kms:*` 위임"과 "dr-admin 도 못 지운다"가 나란히 있어 모순처럼 보인다 — 실제 이유(dr-base 의 Deny 문) 한 줄 필요.
- **'왜' 칸 없음**: A-11 · A-12 · C-8 · B-11 · B-12 · D-9 · D-12 등 11~13장 카드 다수. 1.3(L54)은 모든 카드에 있다고 약속한다.
- **같은 일이 두 카드로**: D-8(L2061)과 C-4(L2074)는 같은 `site` 한 번 실행인데 "C-4 선행 D-8"로 적혀 두 번 하는 것처럼 읽힌다. bootstrap-dr 적용도 4.2(손두영)와 D-3(박승훈)에 다 있다. 차단 담당도 14.1(둘)과 D-10 · E-4(박승훈 혼자)가 다르다.
- **위험한 확인 명령**: B-9 확인(L1723)의 `schedule-key-deletion` 은 거부를 기대하는 **실제 삭제 명령**이다. 정책이 틀리면 키가 삭제 예약된다 — '막히면'에 `cancel-key-deletion` 을.
- **자리표시자 출처 없음**: `<root>`(A-11 L2250 — `.env` 의 `MARIADB_ROOT_PASSWORD`), `<계정>:<토큰>`(4.8 L633 — Gitea 토큰 발급 경로), `<라우터 백본 주소>`(4.3 L554 — 2.5 표에 주소 열 없음), `<rt-data 백본 주소>`(A-15 ④).
- **숫자 · 표기 불일치**: 이미지 캐시 포트 표(L585)는 5000~5003 인데 5004(ghcr)를 쓴다. Gitea 가 `gitea.test.internal` 과 `192.168.20.13:3000` 두 표기. C-3 확인 "앱 9개"(L1398)의 셈 근거. C-7 "매월"(L2301) ↔ build.yml 매월 2일 03:00 ↔ README 매월 1일. A-2 ①(L1118) 콘솔의 "기본 복제 설정"과 dr-base 의 템플릿 리소스가 중복인지.
- **A-15 ① (L2708)**: SSM 세션 사용자에서 `sudo -E … AWS_PROFILE=dump-put` — 유닛 파일이 적어 둔 `AWS_CONFIG_FILE=/root/.aws/config` 를 함께 주지 않으면 같은 이유로 프로필을 못 찾는다.

## 잘 되어 있는 점

- **카드 ↔ 코드 일치도가 높다.** 네 검토자 모두 카드가 가리키는 파일이 전부 실존하고 변수 · 이름(`onprem_egress_cidrs` · `lock_mode` · `admin_cidrs` · `ci_runner_cidrs` · `restore-read` · `dr-site-db-*` · promote.yml ①~⑤ · site.yml destroy 순서)이 코드와 맞는다고 확인했다.
- **원리 장이 초보에게 맞다.** 3장의 고정 틀, '먼저 — 기본' 표, D-2 · 3.8 · 4.10 의 '왜'(SigV4 때문에 역방향 프록시 불가, 파드 주소와 SNAT)는 설명 없이 넘기는 곳이 거의 없다.
- **기대 결과가 있는 상자는 그대로 따라 할 수 있다**(L547 ARN, L625 체크섬, A-15 · D-13 의 `정합일치` · `NoSuchEntity` · 종료 코드). 14.3 R1~R12 ↔ A-15 ①~⑤ · D-13 R 번호, 15.1 사람별 표 ↔ 각 장 카드 번호가 어긋남 없이 맞는다.
- **로컬 시험 결과와 한계를 완료 기준에 같이 적어** '왜 이 확인이 성립하는지'가 분명하다(GOVERNANCE 에서 관리자는 지울 수 있다는 한계 등).

## 고치는 순서 제안

1. **A 묶음(선행 순서, 8건)** — 선행 칸 · 머리글 · 한 줄 주석으로 끝난다. 이것만 고쳐도 "1주차에 무엇을 해야 하는지"가 분명해진다.
2. **B · C 묶음(명령 · 기계 표시, 10건)** — 카드마다 명령 한 상자 또는 `[기계]` 표시 한 줄.
3. **D 묶음(없는 절차, 7건)** — CI 서명 키 · NFS 내보내기 · 서버 인증서 · edge 인증서 배치 · Grafana 스택 · 4.1 도구 설치 · clone. 이것이 가장 손이 간다(각 5~15줄).
4. **E 묶음(확인 · 기대 결과, 4건)** — E-4 · 14.2 는 틀린 문장을 고치는 것이라 먼저 해도 된다.
5. 헷갈리는 곳은 17장 약어 보강과 '왜' 칸 채우기부터.

1~4 를 마치면 "초보가 혼자 따라 할 수 있다"에 닿는다. 그 전까지는 **각 담당자 옆에 설계를 아는 사람이 하나 붙어야** 구축이 된다.
