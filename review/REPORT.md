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
