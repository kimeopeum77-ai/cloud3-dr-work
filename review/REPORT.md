# 3차 온프레미스 검증 — 아침 보고 (2026-10-09)

## 실제 VM 에서 한 것
- db-b CentOS Stream 9 → Rocky 9.7 이전 완료(10-08). 서비스 중단 없음, 재부팅 뒤 유지. 가이드 A-3 을 이 순서로 다시 씀.

## 로컬에서 검증한 것
| 무엇 | 결과 |
|---|---|
| 승격 플레이북 — 실제 db-b 배치(스택 이름 · 볼륨 · postgres-ko-patroni:18 · etcd systemd · bind_address .50.12) | 두 번 실행 실패 0, 데이터 유지 · 쓰기 가능 |
| 라우터 6대 정책 — 2차 netns 시험 틀(3차판 원고) | 251건 실패 0. 69 ~ 73 통과, db-a 1500 · db-b 443 직접 · 1501 막힘 |
| onprem 주소 ↔ 3차판 통신 목록 | 프록시 출발지 · k3s SNAT · itam 6443 · 공통 파일 · MetalLB 모두 일치 |

## 고친 결함(그대로 두면 실제에서 실패했을 것)
1. 복구용 PostgreSQL 이미지 `postgres-ko:18.6` — 실제 db-b 에 없음 → `postgres-ko-patroni:18`
2. 승격 플레이북이 etcd 를 compose 로 내리다 멈춤 — 실제는 systemd → 서비스 멈춤 · 없는 스택 건너뛰기
3. Docker 저장소 `$releasever`=9.7 은 404 → `9` 고정(가이드 · Packer)
4. 골든 이미지 SELinux enforcing → 끔(온프레미스와 같게)
5. Patroni 설정 경로 → `/etc/patroni/patroni.yml`

## 2차 원본 문서와 실제가 다른 곳 (2차 문서는 고치지 않음 — 결정 필요)
| 2차 문서 | 실제 |
|---|---|
| etcd 를 db-a · db-b 에 컨테이너로(DB편 8.7.5) | 프로그램 + systemd(`/etc/etcd/etcd.conf.yml`) |
| Patroni 설정 `/etc/postgresql/patroni.yml` | `/etc/patroni/patroni.yml` |
| 이미지 `postgres-ko:18.6` | `postgres-ko-patroni:18` · `postgres-ko:18` |
| `db_backup.sh` 3시간 덤프(DB편 8.9) | db-a · db-b 모두 없음 → 3차 A-7 · A-8 · A-15 전제가 깨짐(가이드 A-7 '먼저 볼 것'에 적음) |
| 시간 원본 edge .40.12/.14 | db-a · db-b 모두 닿지 않음 |

## 결정이 필요한 것
- 2차 DB편 8.9 백업을 실제로 적용할지 (A-7 의 전제)
- A-2 DRS 관문: db-b 가 이미 Rocky 9.7 → 시험 VM 없이 db-b 에서 바로 해도 되는지
- 복제 계정 `replica` 암호 교체(대화에 한 번 노출, 실제 값이 'replica' 로 약함)

## 못 한 것
- 실제 서버 읽기 전용 현황 수집 — 공유 세션이 닫혀 있음(암호 필요)

## 10-09 낮 — Claude API 교차 검토(크레딧 사용)
| 회차 | 대상 | 요청 · 토큰 | 지적 | 반영 |
|---|---|---|---|---|
| 1 | 카드 57개 + 가리키는 파일 | 57 · 입력 40만 · 출력 11만 | 104(높음 20) | 높음 15 · 중간 약 25 · 낮음 7 반영, 나머지 기각(근거 확인) |
| 2 | 고친 가이드 카드 57개 | 57 · 입력 42만 · 출력 11만 | 56(높음 4) | 높음 4 모두 반영(같은 원인 묶음) |
| 파일 | Terraform 5 · Packer · gitops · k3s · db-b · gw/edge · CI 12묶음 | 12 · 입력 10만 · 출력 6만 | 50 | 높음 · 확실한 중간 중 맞는 것 반영, F1 · F10 기각 |

주요 실제 결함(반영): 데이터 디스크 마운트 순서(A-3) · DRS 시험 VM 정책 경로(D-2) · Terraform 시험이 내 임시 경로를 읽음 · 릴리스가 git 없는 이미지 · 없는 Dockerfile 이름 · DRS CLI 불리언 플래그 · 감사 버킷이 흐름 로그 거부 · SOPS 규칙이 암호문 이름에 안 맞음 · 넣기 역할로 S3 cryptcheck 불가 · 마이그레이션 Job 이 ConfigMap 보다 먼저 · Kyverno 가 Pod Identity 보다 먼저 · B-9 DRS 초기화 누락 · sudo 경로에 rclone 없음 · kubeconfig 권한 · Keycloak 되돌리기 순서 · 2차 db_backup.sh 원문을 onprem 에 둠.
기각 예: edge 프록시 주소(머신 주소가 맞음), lego 와일드카드 파일 이름(5.5.2 에 --cert.name 있음 — 실제 받아 확인), VMware NVMe BIOS(실제 확인), 워크플로 plan 잠금(이미 -lock=false).
남은 것: 중간 · 낮음 정리는 클라우드 원격 에이전트가 비공개 저장소 kimeopeum77-ai/cloud3-dr-work 의 브랜치 triage-medium-low 에서 진행(로컬에는 PR 확인 뒤 반영 필요).
결정 필요(추가): Argo CD UI 를 프록시로 열지(argocd.nube.it.kr 은 영역 · 설정에만 있고 nginx · 통신 없음) 아니면 sec-1 CLI 로만.

## 10-09 오후 — 추가 검증
- Argo CD 10.10.0 · k3d 실제 동기화: 마이그레이션 Job 옛 PreSync 는 첫 동기화 실패(CreateContainerConfigError), 고친 Sync 웨이브 1 은 성공 → A-5 · README 기록
- API 정책 3차판 ↔ onprem: c3.py 의 itam-node 6443 sed 가 생성 문서에서 두 줄로 쪼개지던 결함(내 실수) 고침 · 실제로 쳐서 확인, nfs-srv 2049(통신 73) 확인 추가
- API 개요 ↔ 가이드: **콜드 대기에서 진행표 순서가 깨짐**(키를 없는 클러스터에 넣고, DB 를 없는 서브넷에 띄움) → 14.1 · D-10 · E-4 · 3.11 순서를 '키 풀기 → 복구 사이트 적용 → DB → 키 반입 · 앱'으로
- 결정 추가: ① GitHub 승인 3명 강제는 무료 플랜이면 공개 저장소만 — 공개로 둘지 유료로 할지 ② 출구: 개요는 NAT 인스턴스(월 $13), 가이드 · Terraform 은 NAT 게이트웨이(IAM 을 만들 수 없어서) — 개요 비용 표를 고칠지 ③ 개요의 덤프 보관(준수 모드 · 일주월 세대 · Glacier) ↔ 가이드(거버넌스 · 35일)
- API 따라 하기 검토 2회(가이드를 단계 순서대로 실제로 따라 한다고 보고): 반영 — 키 만들기(B-10 ①~④)를 1주차 첫날로 · B-4 가 dr-base 전에 DRS 초기화 · 바깥 주소 · 선행 표 10여 곳 · C-3 클러스터 등록을 선언형으로(호스트 출발지 .20.21 은 통신 70 에 막힘) · B-8 관리자 PC 프록시 제거 · ECR 로그인 · 14.1 각자 자기 머신 · E-3 내보내기 · 3.12 스테이징 VPC
- 남은 것(다음 세션): 1일차 카드가 bootstrap-dr 전에 `dr` 프로필을 씀(B-2 · A-2 · D-3 순서) · bootstrap 적용을 B-2 · D-3 두 카드가 함께 지시 · CI 서명 키(ci.key) 만드는 카드 없음 · GitHub 사본 푸시 미러 설정 카드 없음 · 관리자 PC 에 argocd CLI · C-5 CA 파일이 손두영 PC 에만 · 클라우드 세션(CLOUD_TASK.md) PR 들여오기
- API 사용: 카드 2회 · 파일 1회 · 문서 2회 · 따라 하기 2회 — 입력 약 140만 · 출력 약 38만 토큰(남은 조직 크레딧 약 $30 이하)
