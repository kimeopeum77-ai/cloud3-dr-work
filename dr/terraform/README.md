# dr/terraform — 3차 재해 복구의 AWS 쪽

구축 가이드(CLD-BUILD-DR) AWS 카드가 가리키는 Terraform 이다. 공식 공급자(aws 6.68 · helm 3.3 · kubernetes 3.3)와 공개 모듈(terraform-aws-modules/vpc 6.7.3 · eks 21.29.0)만 쓴다. 계정 번호는 코드(.tf)에 없다 — 프로필이 계정을 정하고, 계정 번호 · 공인 IP 같은 실제 값은 GitHub 저장소 변수에 둔다(비밀 값은 두지 않는다 — 아래 "바꿔 적용할 때"의 표).

## 루트 다섯 — 순서대로

| 순서 | 루트 | 계정 | 누가 · 언제 | 만드는 것 | 카드 |
|---|---|---|---|---|---|
| 1 | `bootstrap-dr` | DR 전용 | 사람(관리자) · 한 번 | state 버킷 · GitHub OIDC 역할(plan · apply · 이미지 빌드) · 예산 경보 · 팀원 IAM 사용자(읽기 전용 · MFA 필수) | B-2 · D-3 · C-7 · 4.2 |
| 2 | `backup` | 백업 · 감사 | 사람(관리자) · 한 번 | 덤프 버킷(Object Lock 기본 30일 · 35일 수명 주기) · 감사 버킷 · CloudTrail · Roles Anywhere(`dump-put` · `restore-read`) · 변경 시도 경보 · GuardDuty(기본 탐지 + S3 데이터 이벤트, 심각도 7 이상 메일) · 사람 사용자 + `bk-admin` | D-6 · E-3 · B-4 · C-8 |
| 3 | `dr-base` | DR 전용 | 사람(관리자) · 늘 켜 둠 | KMS 키 · DRS 복제 설정(스테이징 VPC · 1500 보안 그룹 · 시점 정책) · ECR · 공개 영역 · Roles Anywhere(`drs-agent-install` · `ecr-push` · `acme-dns` · `grafana-read`) · 복구 사이트용 역할 · GuardDuty · CloudTrail · 경보 | B-9 · D-7 · B-4 · D-5 · C-6 · C-8 |
| 4 | `site` | DR 전용 | GitHub Actions(`gh-dr-apply`) · 재해 · 훈련 때 세우고 그날 지움 | 복구 VPC · (침해 모드) 클린룸 VPC · EKS Auto Mode · ALB · 대상 그룹 · (조건부) WAF · 사설 영역 · (전환 때) 공개 이름 | D-8 · C-4 · D-9 · D-11 |
| 5 | `site-apps` | DR 전용 | GitHub Actions · site 다음 | Kyverno · Argo CD(온프레미스와 같은 차트 · 값) · DR 앱 다섯 · TargetGroupBinding · Kyverno 의 ECR 읽기(Pod Identity) | C-5 |

GitHub 역할에는 IAM 쓰기가 없다 — 복구 사이트가 쓰는 역할은 3 이 미리 만들고, 4 · 5 는 이름으로 찾아 넘겨 쓰기만 한다(`iam:PassRole`). 원리 설명은 가이드 3.13.

골든 이미지(AMI)는 Terraform 이 아니라 Packer 로 굽는다 — `../packer/`(C-7).

## 처음 한 번(관리자 PC) — 2026-10-21 적용 완료, 기록으로 둔다

그때는 값을 PC 의 `~/dr-tfvars/` 에 두었다. 지금 값의 원본은 저장소 변수이고, 바꿔 적용할 때는 아래 `apply.ps1` 을 쓴다.

```bash
mkdir -p ~/dr-tfvars
for r in bootstrap-dr backup dr-base site; do cp $r/example.tfvars ~/dr-tfvars/${r%-dr}.tfvars; done   # 값을 채운다(저장소 밖)
cd bootstrap-dr
terraform init -backend-config="profile=dr" && terraform apply -var-file ~/dr-tfvars/bootstrap.tfvars   # 이미 적용됨(2026-10-21) — 바꿀 때만
terraform init -migrate-state -backend-config="profile=dr"   # state 를 방금 만든 버킷으로(처음 한 번은 backend.tf 없이 적용 — 2026-10-21 적용 · 이전 끝, 저장소는 이제 backend.tf)
cd ../backup  && terraform init -backend-config="profile=dr" && terraform apply -var-file ~/dr-tfvars/backup.tfvars
aws drs initialize-service --profile dr --region ap-northeast-2   # dr-base 키 정책이 가리키는 DRS 서비스 연결 역할을 먼저 만든다(B-9 · D-7)
cd ../dr-base && terraform init -backend-config="profile=dr" && terraform apply -var-file ~/dr-tfvars/dr-base.tfvars
```

`backup` 의 state 도 DR 전용 계정 버킷에 둔다(백엔드 프로필 `dr`, 공급자 프로필 `bk`). `backup` 을 `dr-base` 보다 먼저 — DR 계정의 CloudTrail 이 감사 버킷에 쓰려면 그 버킷 정책이 먼저 있어야 한다.


### 바꿔 적용할 때 — CI 가 plan, 관리자 PC 가 적용

`bootstrap-dr` · `dr-base` · `backup` 은 IAM · KMS · DRS · 백업 계정을 다루므로 CI 에 쓰기 권한을 주지 않는다(무료 비공개 저장소라 main 보호 규칙이 없다). 대신 plan 은 CI 가 만들고, 사람은 그 plan 을 명령 한 줄로 적용한다.

1. PR — `dr-plan` 워크플로(`.github/workflows/dr-plan.yml`)가 읽기 전용 역할(`gh-dr-plan`)로 `bootstrap-dr` · `dr-base` 를 plan 하고 요약(추가 · 변경 · 삭제 · 교체와 자원 목록)을 PR 댓글로 남긴다.
2. main 에 합치면 같은 plan 을 파일로 남긴다(실행 결과물 `plan-<루트>`, 하루 보관).
3. 관리자 PC(PowerShell, 저장소 루트) — 처음 한 번 `winget install --id GitHub.cli -e` 뒤 새 창에서 `gh auth login`(`apply.ps1` 이 plan 파일 · 저장소 변수를 `gh` 로 받는다):

```powershell
.\dr\apply.ps1 dr-base        # main 의 plan 파일을 받아 그대로 적용
.\dr\apply.ps1 bootstrap-dr
.\dr\apply.ps1 backup         # GitHub 가 백업 계정에 닿지 않게(D3) 이 PC 에서 plan 한 뒤 적용
```

`apply.ps1` 이 하는 일 — `aws` 로그인 확인(만료면 `aws login`), plan 뒤에 그 루트가 바뀌지 않았는지 확인, Terraform 판 확인(저장된 plan 은 같은 판에서만 적용된다 — 워크플로는 1.16.6), 변경 목록 표시, **삭제 · 교체가 있으면 멈춤**(의도한 경우만 `-AllowDestroy`), `yes` 를 받은 뒤 `terraform apply tfplan`. 저장된 plan 은 그 사이 state 가 바뀌었으면 Terraform 이 적용을 거부한다.

변수의 원본은 저장소 변수다 — PC 의 `~/dr-tfvars/` 는 쓰지 않는다(2026-10-27 `bootstrap.tfvars` 에 `people` 이 빠져 plan 이 팀원 사용자 4명을 지우려 했다).

| 저장소 변수 | 쓰는 루트 | 값 |
|---|---|---|
| `PLAN_ROLE_ARN` | 둘 다 | bootstrap-dr 출력 `gh_plan_role_arn` |
| `DR_ACCOUNT_ID` | 셋 다 | DR 전용 계정 번호(bootstrap-dr · dr-base 의 `account_id`, backup 의 `dr_account_id`) |
| `ALERT_EMAIL` | 셋 다 | 경보 메일 |
| `DR_PEOPLE` | bootstrap-dr | 팀원 IAM 사용자, JSON 목록 |
| `DR_RELEASE_SIGNERS` | bootstrap-dr | 릴리스 서명 담당(B-8) — ECR compweb 에 서명을 올릴 팀원, JSON 목록(`DR_PEOPLE` 안의 이름). 없으면 `[]` |
| `ONPREM_EGRESS_CIDRS` · `KMS_ADMIN_USERS` | dr-base | JSON 목록 |
| `ONPREM_CA_CERT` | dr-base · backup | 온프레미스 CA 공개 인증서 PEM(B-3) |
| `BK_ACCOUNT_ID` | backup | 백업 · 감사 계정 번호 — `apply.ps1` 이 `bk` 로그인 계정을 이 값과 대조하고, 공급자 `allowed_account_ids` 로도 건다 |
| `BK_LOCK_MODE` · `BK_RESTORE_READ_ENABLED` | backup | `GOVERNANCE` · `false` 등 |

`dr-plan` 은 `PLAN_ROLE_ARN` · `DR_ACCOUNT_ID` 가 없으면 건너뛴다. 처음 한 번(`init -migrate-state` 등)과 state 이전은 위 "처음 한 번" 절처럼 손으로 한다.

## 복구 사이트(GitHub Actions)

저장소 루트 `.github/workflows/dr-site.yml`(모노레포라 GitHub 가 읽는 루트에 둔다 — `dr/terraform/site` · `site-apps` 가 바뀔 때만 돈다) — PR 에서는 plan, main 에 합쳐지면 site → site-apps 를 apply, 수동 실행은 입력 `action` 으로 `apply`(기본 — 변수만 바꾼 전환 · WAF) 또는 `destroy`(site-apps → site 순서로 지운다). main 합치기는 저장소 보호 규칙으로 **승인 3명**(5명 중 3명) — GitHub 무료 플랜에서는 공개 저장소에서만 걸 수 있다(비공개면 유료 플랜). **지금 저장소(비공개 · 무료)에는 이 규칙이 없다**(API 403, 2026-10-22 확인) — 쓰기 권한이면 누구나 main 에 넣을 수 있으므로 `APPLY_ROLE_ARN` 은 훈련 때만 넣고 끝나면 지운다. 저장소 변수: `PLAN_ROLE_ARN` · `APPLY_ROLE_ARN`(bootstrap 출력), `ADMIN_CIDRS` · `ALLOWED_CIDRS`(JSON 목록), `DNS_SWITCHED` · `WAF_ENABLED` · `CLEANROOM_ENABLED`, `EKS_ADMIN_ARNS`(JSON 목록) — `PLAN_ROLE_ARN` · `APPLY_ROLE_ARN` 이 비어 있으면 워크플로는 건너뛴다. OIDC 신뢰는 bootstrap-dr 변수 `github_org` · `tf_repo` · `image_repo`(기본 `kimeopeum77-ai` / `cloud3-dr-work`)와 번호 `github_org_id` · `tf_repo_id` · `image_repo_id`로 정한다 — 저장소의 OIDC sub 가 변경 불가 형식(`repo:<계정>@<번호>/<저장소>@<번호>:…`)이기 때문이다 — 세 역할(plan · apply · 이미지)이 같은 저장소를 믿으므로 apply · 이미지 역할을 맡을 수 있는 main 합치기는 보호 규칙으로 막아야 한다. EKS API 는 관리 대역에만 열려 있어, 워크플로가 실행하는 동안만 러너 주소 `/32` 를 더했다가(`ci_runner_cidrs`) 끝나면 뺀다. `ADMIN_CIDRS` 는 30개까지(Keycloak `/admin` 허용 규칙을 3개씩 나눠 담는다).

GitOps 저장소가 비공개면 저장소 **비밀** `GITOPS_TOKEN`(읽기 전용 · 기한 있는 토큰)을 넣는다 — site-apps 가 Argo CD 저장소 비밀을 만든다(토큰은 state 에 남는다). 공개면 비워 둔다. 워크플로는 한 번에 하나만 돈다(`concurrency`), 수동 실행 입력은 `apply` · `destroy` 중에서 고른다.

`site` 는 `dr-base`(3 — D-5 · B-9)가 만든 역할 · 공개 영역을 이름으로 찾으므로 그것이 먼저 적용되어 있어야 한다. 관리자 PC 에서 plan 만 볼 때(잠금을 걸지 않는다):

```bash
cd site && terraform init -backend-config="profile=dr" && terraform plan -lock=false -var=profile=dr "-var=admin_cidrs=[\"<관리자 대역>/32\"]" "-var=allowed_cidrs=[\"<사용자 대역>/24\"]"   # 값은 example.tfvars 와 저장소 변수 ADMIN_CIDRS · ALLOWED_CIDRS
```

## 권한 · 순서에서 지킬 것

- **공개 영역 지우기 거부는 dr-base 가 붙인다**(`gh-dr-apply` 의 인라인 정책 `protect-public-zone`). bootstrap-dr 의 거부는 영역 전체가 아니다 — site 가 사설 영역 `nube.it.kr` 을 그날 지워야 하기 때문.
- **EKS 는 IRSA 를 만들지 않는다**(`enable_irsa = false`) — OIDC 공급자는 IAM 쓰기라 `gh-dr-apply` 가 못 만든다. 파드 자격은 Pod Identity 만.
- **대상 그룹에 `eks:eks-cluster-name` 태그를 붙이지 않는다** — TargetGroupBinding 이 쓰는 대상 등록 · 해제 · 상태 조회는 태그 조건이 없다(관리형 정책 원문 확인). 붙이면 Auto Mode 가 Terraform 의 대상 그룹을 고칠 수 있게 된다.
- **site-apps 를 지울 때 Kyverno 가 마지막** — 이름공간 · TGB 가 Kyverno 에 기대게(`depends_on`) 해, 실패 시 거부 웹훅이 남아 지우기를 막지 않게 한다.
- **흐름 로그** — 스테이징 · 복구 · 클린룸 VPC 모두 감사 버킷 `flow/` 로(C-8). 감사 버킷의 객체는 누구도 지울 수 없다(버킷 정책 `NoDelete`, 수명 주기 180일만).
- **`kms-key-admin` 은 `kms_admin_users`(dr-base 변수)에 적은 IAM 사용자만 MFA 로 맡는다** — 계정 관리자 세션으로는 못 맡는다. 단 AdministratorAccess 는 역할 신뢰 정책 자체를 바꿀 수 있어, 완전한 분리는 Organizations SCP 가 있어야 한다(지금은 경보로 본다).
- `account_id` 를 주면 다른 계정에는 적용을 거부한다(`allowed_account_ids`) — `apply.ps1` · `dr-plan` · `teardown.sh` 는 저장소 변수 `DR_ACCOUNT_ID` · `BK_ACCOUNT_ID` 로 늘 준다.

## 확인한 것(2026-10-21, AWS 에는 적용하지 않음)

| 무엇 | 결과 |
|---|---|
| `terraform validate` · `fmt` | 다섯 루트 통과(Terraform 1.16.6) |
| `tflint`(`.tflint.hcl` — terraform recommended + aws 0.49.0) | 다섯 루트 지적 없음 |
| `terraform test`(가짜 공급자로 plan) | bootstrap 1 · backup 2(평소 · 되돌리기 켬) · dr-base 1 · site 3(평소 · 재해 · 관리 대역 7개) · site-apps 1 — 모두 통과. 대상 그룹 태그 · IRSA 없음 · 흐름 로그 · 공개 영역 보호 · 저장소 비밀 없음(토큰 없을 때)도 본다 |
| 복구 사이트 겹(gitops `dr/`) | kustomize 빌드 — 서비스 ClusterIP · 0 개, CA 묶음 ConfigMap, 수집 CronJob 멈춤(2026-10-08) |
| Kyverno 정책 `credentials.providers: [amazon]` | Kyverno 3.9.1 CRD 스키마에 있음(2026-10-08) |

## AWS 읽기 전용 확인(2026-10-21, DR 계정 · 아무것도 만들지 않음)

| 무엇 | 결과 |
|---|---|
| 계정 상태 | 이 구성은 아직 한 번도 적용되지 않았다 — state 버킷 · 역할 · 영역 · KMS · EKS 모두 없음(기본 VPC · 예산 2개만) |
| `bootstrap-dr` 실제 plan | 오류 없음 — 24개 생성 |
| `dr-base` 실제 plan | 오류 없음 — 58개 생성 |
| `site` 실제 plan | dr-base · bootstrap-dr 가 만들 역할 3개 · 공개 영역이 없어서만 실패(순서대로면 정상) |
| IAM Access Analyzer | 정책 25개(ARN 은 예상 값으로 채워 렌더) — 오류 · 보안 경고 0. `gh-dr-plan` 신뢰에 '브랜치를 지정하라' 경고 1건은 PR 토큰 `sub`(`repo:…:pull_request`)에 원래 브랜치가 없어서이고, 역할은 ReadOnly 라 그대로 둔다 |
| 참조 이름 | 관리형 정책 13개 · EKS 접근 정책 · ALB SSL 정책 · AZ a/c · `t3.small` 모두 있음. EKS 표준 지원 1.34 ~ 1.37(기본 1.37) |
| DRS | 서비스 연결 역할 있음(초기화됨) — dr-base 키 정책의 선행 조건 충족 |
| 버킷 이름 | `nube-it-kr-dr-tfstate` · `-dump` · `-trail` 모두 비어 있어 쓸 수 있음 |
| Helm 차트 | kyverno 3.9.1 · argo-cd 10.10.0 · argocd-apps 2.0.6 저장소에 있음 |
| **도메인 `nube.it.kr`** | 2026-10-21 확인 때 공개 DNS 에 없었음(NXDOMAIN) — 같은 날 구매. dr-base 적용 뒤 등록처에 출력 `public_zone_name_servers` 4개를 넣어야 site 의 ACM 검증 · edge 의 lego 가 된다 |

## 시험하지 못한 것

실제 AWS 적용 전부 — 특히 DRS 복제 설정(서비스 초기화 뒤), Roles Anywhere 의 CN 조건, EKS Auto Mode 의 TargetGroupBinding(대상 그룹 태그 포함), Kyverno 의 ECR 서명 읽기(Pod Identity), 계정 사이 CloudTrail · 흐름 로그 쓰기.

## 팀원 임시 비밀번호(bootstrap-dr)

`people` 의 콘솔 로그인은 Terraform 이 임시 비밀번호로 만들고, 첫 로그인에서 반드시 바꾼다(`password_reset_required`).
비밀번호는 `people.pgp.b64`(공개키)로 암호화해 출력한다 — 개인키는 계정 소유자 PC 의 gpg 에만 있다.

```bash
cd dr/terraform/bootstrap-dr
terraform output -json people_encrypted_passwords | python3 -c 'import json,sys; [print(k) for k in json.load(sys.stdin)]'
terraform output -json people_encrypted_passwords | python3 -c 'import json,sys; print(json.load(sys.stdin)["psh"])' | base64 -d | gpg -d
```

로그인 주소는 `https://<DR 계정>.signin.aws.amazon.com/console`. 사람마다 따로 전한다. 다시 주려면 `terraform apply -replace='aws_iam_user_login_profile.people["psh"]'`.

## 프로젝트 종료(2026-11-09)

| 언제 | 무엇 | 어떻게 |
|---|---|---|
| 11-07 18:00 KST | 미리 알림 메일(dr-alerts) | `dr-base` `sunset.tf` — EventBridge Scheduler 1회 → Lambda `dr-sunset` |
| 11-09 18:00 KST | **DRS 복제를 끊는다**(원본 서버 연결 끊기 · 삭제 → 복제 서버 · 스테이징 디스크가 사라져 비용이 멈춘다) → 전체 삭제를 메일로 알림 | 같은 예약 |
| 그 뒤 | **전체 삭제**(되돌릴 수 없다) — DRS → site-apps → site → dr-base → backup | 계정 주인이 관리자 PC 에서 `dr/teardown.sh`(목록만) → `dr/teardown.sh --yes`('destroy' 입력) |

- 날짜를 미루려면 `dr-base` 변수 `sunset_at`(KST)을 바꿔 다시 적용한다
- 덤프 버킷 Object Lock 은 **GOVERNANCE 로 둔다** — COMPLIANCE 면 보존 기간(30일) 동안 아무도 못 지운다
- 전체 삭제는 GitHub Actions 로 하지 않는다 — 모든 것을 지울 권한을 CI 에 줘야 하기 때문
- bootstrap-dr(state 버킷 · OIDC 역할 · 예산 · 팀원 IAM)과 계정 해지는 스크립트가 끝에 안내하는 대로 손으로
