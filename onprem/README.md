# onprem — 3차 재해 복구의 온프레미스 쪽 설정 파일

구축 가이드(CLD-BUILD-DR) 카드가 가리키는 파일이다. **직접 만든 스크립트 · 역할은 두지 않는다** — 각 도구의 설정 파일과 2차에 이미 있는 절차만 쓴다. 명령은 가이드 카드에 있다.

| 폴더 | 무엇 | 어떻게 쓰나 |
|---|---|---|
| `infra/files/<머신>/root/` | 그 머신의 `/` 아래에 놓을 설정 파일(k3s · nft · systemd · rclone · lego · 저장소 · AWS 프로필 · 승격 플레이북) | 가이드 4.8 ⑥ — 관리자 PC 에서 `tar` 로 넘긴다(2차처럼 사람이 놓는다) |
| `infra/files/<머신>/stacks/<이름>/` | compose 스택(gw 프록시 · 레지스트리, sec-1 러너) | 그 머신의 `/opt/stacks/<이름>/` 에 놓고 `docker compose up -d` |
| `infra/files/itam-{1,2,3}/root/` | **itam k3s 3노드**(2026-10-21 설계 변경) — k3s `config.yaml` · `registries.yaml` · 자동 설치 차트 · firewalld 영역 · chrony · DNS | Ansible 로 뿌린다(Gitea 에 올린 뒤). 아래 'itam k3s 3노드' |
| `db/` | DB 에 한 번 돌리는 SQL(비밀 값 없음) — itam k3s 노드 주소 계정 | 쓰기 노드에서 root 로(파일 머리말) |
| `infra/routers/` | 라우터 공통 파일에 더할 통신 69 ~ 73 · rt-dmz NAT 한 줄 | 2차 공통편 3.6 절차(PR → `fw-release`) |
| `gitops/` | Argo CD 가 배포하는 Keycloak · 점검 웹 · MetalLB 주소 풀 · Kyverno 정책 | 새 Gitea 저장소 `netseg/gitops`(공개, 비밀 값은 SOPS 암호문만) |
| `ci/release.yml` | 점검 웹 이미지 빌드 · 검사 · 서명 · ECR 복사 | `web/compweb` 저장소의 `.gitea/workflows/` |
| `dns/` | 산 도메인 분할 DNS 영역 | edge-a bind9 |

## 쓰는 도구 — 모두 공식 배포판

| 일 | 도구 | 카드 |
|---|---|---|
| 바깥 HTTPS 출구 | squid(공식 이미지 `ubuntu/squid`) | D-2 |
| k3s 설치 · 차트 | k3s 에어갭 설치 · `config.yaml` · `registries.yaml`. itam 의 MetalLB · Kyverno 는 Argo CD 가 공식 차트로 깐다(`gitops/apps/*-chart-itam.yaml`) | C-2 |
| 배포 · 클러스터 등록 | Argo CD · `argocd cluster add` · ksops(공식 이미지) | C-3 |
| 서명 · 정책 | cosign · Kyverno `ImageValidatingPolicy` | B-7 · B-8 |
| 덤프 사본 · 복원 검증 | 덤프는 Gitea `netseg/infra` `files/db/db-dump.sh`(3시간마다 `/var/lib/docker/backup/db`), 사본 유닛 `db-dump-nfs` · `db-dump-s3` 도 그쪽이 놓는다. 여기에는 rclone 암호화 원격(crypt) 설정 형식(`rclone.conf`)만 | A-7 · A-8 |
| 키 나눠 보관(5명 중 3명) | SOPS `shamir_threshold` + age(Windows 판) | B-10 · B-13 |
| 공인 인증서 | lego(DNS-01, Route 53) | D-5 |
| CA · 인증서 | openssl | B-3 |
| 패키지 저장소 | Gitea 패키지(generic · helm) API | B-15 · 4.8 |
| DB 승격 | Ansible 플레이북(`files/db-b/root/opt/dr-promote/`) — 순서가 길어 플레이북으로 둔다 | A-10 |
| 되돌리기 | 최종 덤프는 `db-dump.service` · rclone(`restore-read` 프로필) · 2차 적재 절차, 복구 사이트 덤프 사본은 `db-dump-aws.{service,timer}`(승격 플레이북 ⑤가 켠다) | A-15 · D-13 |

## 3차에서 정한 이름 · 값

| 무엇 | 값 |
|---|---|
| 산 도메인 | `nube.it.kr`(2026-10-21 구매 — **Route 53 NS 위임은 dr-base 적용 뒤**, 출력 `public_zone_name_servers` 4개를 등록처에) — 앱은 `<앱>.nube.it.kr`, edge 의 새 이름 server 블록은 `infra/files/edge-*/root/etc/nginx/conf.d/nube.it.kr.conf` |
| AWS 이름 | 덤프 버킷 `nube-it-kr-dr-dump` · 감사 `nube-it-kr-dr-trail` · state `nube-it-kr-dr-tfstate` · EKS `nube-dr` · KMS `alias/drs-replication` · 역할 `dump-put` `restore-read` `drs-agent-install` `ecr-push` `acme-dns` · Roles Anywhere `netseg-internal-ca` / `onprem-servers` — 전체 표는 가이드 4.11 |
| DB 이름 | `db-pg.nube.it.kr`(→ 192.168.50.13) · `db-maria.nube.it.kr`(→ 192.168.50.11) |
| 복구 VPC 대역 | `10.80.0.0/16` |
| 새 통신 | 69 프록시 3128 · 70 허브 → itam 6443 · 71 DRS 1500 · 72 ghcr 캐시 5004 · 73 db-b → nfs-srv 2049(2차 최종판 마지막이 68) — 근거는 망분리 정책 기술문서 3차판 |
| gw | 포워드 프록시 `192.168.40.15:3128` · 캐시 5004 = ghcr.io · 미러 경로 `/rocky-vault/` |
| DRS 시험 VM | `192.168.50.23`(A-2 시험 뒤 지운다) |
| nfs-srv 덤프 자리 | `192.168.60.11:/srv/nfs/db-dump` |
| 승인 · 키 | 팀원 5명 중 3명 |
| 판 | k3s v1.36.5+k3s1 · MetalLB 차트 0.16.1 · Argo CD 차트 10.10.0(v3.5.4) · Kyverno 차트 3.9.1(v1.19.1) · ksops 4.5.1 · cosign 3.1.3 · age 1.3.2 · sops 3.13.3 · rclone 1.75.1 · lego 5.5.2 · aws_signing_helper 1.8.5 · trivy 0.75.0 · docker CLI 29.8.2 |

## itam k3s 3노드(2026-10-21 설계 변경)

itam 구간 k3s 는 `itam-node` 한 대가 아니라 **itam-1 · itam-2 · itam-3**(192.168.10.21 · .22 · .23) 세 대가 모두 server(컨트롤 플레인 + 워커, 내장 etcd)다. `infra/files/itam-node/` 의 k3s 파일(단일 노드 · node-ip .21 · SNAT)은 **쓰지 않는다** — itam-node(.24)는 이관이 끝날 때까지 Docker 그대로.

| 파일 | 세 노드 차이 | 메모 |
|---|---|---|
| `etc/rancher/k3s/config.yaml` | itam-1 만 `cluster-init: true`, 2 · 3 은 `server: https://192.168.10.21:6443` · `node-ip` | `token-file: /etc/rancher/k3s/cluster-token` — 토큰은 저장소에 두지 않는다(Ansible vault, 0600). `tls-san` 은 세 주소 |
| `etc/rancher/k3s/registries.yaml` | 같다 | itam-node 것 그대로(gw 캐시 · Gitea `pull`) — `GITEA_PULL_PASSWORD` 는 배포 때 채운다 |
| (없음) | — | Kyverno · MetalLB 는 k3s 자동 설치 파일로 깔지 않는다 — Argo CD(`gitops/apps/*-chart-itam.yaml`) |
| `etc/firewalld/zones/public.xml` | 같다 | SSH(192.168.10.1) · 6443(허브 192.168.20.11) · `forward`(서비스로 오는 연결이 FORWARD 로 파드까지) |
| `etc/firewalld/zones/k3s.xml` | 같다 | **새 영역** — 출발지 세 노드만: 6443 · 2379-2380 · 10250 · 8472/udp · 7946/tcp+udp(MetalLB) |
| `etc/firewalld/zones/trusted.xml` | 같다 | 파드 10.42/16 · 서비스 10.43/16 |
| `etc/chrony.conf` | 같다 | 192.168.40.12 · .14 — 바깥 풀은 닿지 않아 지금 세 노드 다 시간 미동기 |
| `etc/NetworkManager/conf.d/90-dns.conf` | 같다 | 전역 DNS 192.168.40.12 — 지금 세 노드 `resolv.conf` 가 비어 있다 |

라우터 통신 70(`infra/routers/matrix.yml`)은 허브 → 세 노드 6443 으로 넓혔다.

**파드 출발지 — 노드 주소(2026-10-21 결정)**: SNAT 를 두지 않는다(단일 노드 설계의 `k3s-snat` 은 쓰지 않는다). 파드는 노드 주소 .21 ~ .23 으로 나가므로 앱 주소(.11 ~ .14)에 묶여 있던 것을 노드 주소로 넓힌다.

| 무엇 | 파일 | 바꾸는 것 |
|---|---|---|
| 라우터 | `infra/routers/matrix.yml`(원본은 Gitea `netseg/infra`) 통신 13 · 16 · 51 · 50 | 출발지 `ITAM_NODES`(세 노드) → MaxScale 50.11:3306 · HAProxy 50.13:5432 · Wazuh API 20.12:55000. 옛 74 · 75 를 합쳤다. 443(→ 40.10) · DNS · NTP · 로그는 `192.168.10.0/24` 로 열려 있다 |
| MariaDB 계정 | `db/itam-k3s-mariadb-accounts.sql` | `glpiuser` · `ocs` 를 세 노드 주소로 — 비밀번호는 앱 주소 계정의 해시를 옮긴다(파일에 비밀 없음). 쓰기 노드에서 한 번, 복제로 db-b 에 |
| PostgreSQL | 없음 | HAProxy(50.13)가 출발지를 거르지 않고, pg_hba 는 HAProxy 주소(50.x)를 본다 — 라우터만 열면 된다(점검 웹은 SSL 필수 그대로) |

모든 앱을 옮긴 뒤 2차의 앱 주소 출발지 규칙(rt-data `.11 · .12 → 3306`, `.13 · .14 → 5432 · 5433`, `.13 → 55000`)과 옛 계정(`glpiuser@.11` · `ocs@.12`)은 지운다. 같은 노드의 어느 파드든 DB 포트까지는 닿게 되므로, 앱 구분은 DB 계정 · 비밀번호가 맡는다. Wazuh(20.12) 머신 방화벽이 55000 을 .13 으로만 받는다면 그것도 넓혀야 한다(확인 못 함).

**배포 순서** — 시간 · DNS(40.12 · .14 가 켜져 있어야 한다) → firewalld 영역 넣고 `firewall-cmd --reload` → 토큰 파일 → itam-1 `k3s` 켜기 → 붙은 뒤 itam-2 · 3. k3s 바이너리(v1.36.5+k3s1)는 세 노드에 이미 있다(서비스는 disabled).

**아직 정하지 않은 것**

- **MetalLB 주소 · 전환** — 서비스 주소 .11(GLPI) · .12(OCS) · .13(점검 웹) · .14(NetBox)는 지금 itam-node(.24) 인터페이스에 붙어 있다. k3s 에 같은 주소를 주면 겹치므로, 앱마다 itam-node 에서 주소를 떼고 MetalLB 풀(`gitops/metallb-itam/pool.yaml`, 지금 .13 만)에 넣는 전환 순서가 필요하다.
- **API 한 주소** — Argo CD 등록(`gitops/apps/*` 의 `destination.server`)은 .21 하나다. itam-1 이 죽어도 허브가 붙어 있게 하려면 VIP(kube-vip 등)를 둘지 정한다.
- **자원** — 노드마다 2 vCPU · 3.5 GiB. 컨트롤 플레인(etcd) + GLPI · NetBox(+worker · redis) · OCS · 점검 웹을 올리기에 빠듯하다.
- GLPI · OCS · NetBox 의 k8s 매니페스트(gitops)는 아직 없다.

## 로컬에서 확인한 것(2026-10-08)

| 무엇 | 결과 |
|---|---|
| squid 허용 목록(공식 이미지) | 허용 도메인 200, 그 밖 · 다른 출발지 · 평문 403 |
| Kyverno 두 서명(k3d + cosign 3.1.3) | 서명 없음 · CI 만 거부, 둘 다 허용. cosign 3 은 `--new-bundle-format=false` 가 있어야 Kyverno 가 읽는다 |
| Keycloak 무중단(k3d + MariaDB) | 재배포 150초 동안 707건 성공 · 실패 0 |
| 승격 플레이북(PG 주 · 대기 + MariaDB GTID 복제본) | 두 번 실행 실패 0 — 승격 · 쓰기 · 데이터 유지 |
| 되돌리기(2026-10-08 — 같은 구성으로 재해 흉내) | 승격(컨테이너 이름을 2차와 같게) 실패 0 → 2차 `db_backup.sh` 원문 종료 0 → 기존 클러스터 덮어쓰기 · 빈 새 스택 적재 두 갈래 모두 정합 스냅숏 차이 0 |
| MariaDB 복제 다시 받기(가이드 A-3 명령) | IO · SQL Running, 그 뒤 새 행 넘어옴 |
| rclone 암호화 사본 | 하루 한 벌만 골라 복사 · 암호문 · `cryptcheck` 0 차이 · 복원 |
| SOPS 5명 중 3명(Windows 판, 가이드 B-10 명령 그대로) | 3명 조합 10/10, 2명 0/10, 4명 성공, 평문 없음. 같은 파일을 Linux sops 로도 풀림 |
| nft · compose · 영역 파일 · 매니페스트 | `nft -c` · `docker compose config` · `named-checkzone` · k3d 서버 검증 통과 |
| 점검 웹 마이그레이션 Job 순서 — Argo CD 10.10.0 · k3d(2026-10-09) | 옛 PreSync 는 첫 동기화에서 `CreateContainerConfigError`(설정 ConfigMap 이 아직 없음), 고친 Sync 웨이브 1 은 ConfigMap → Service → Job(완료) → Deployment 순서로 `Synced · Healthy` |
| 라우터 6대 정책 — 실제 패킷(2026-10-09) | 2차 네임스페이스 시험 틀(`netseg-lab.py`, 3차판 원고)로 251건 실패 0 — 통신 69 ~ 73 통과(71 은 rt-data 정책 경로 → rt-dmz masquerade), db-a 1500 · db-b 443 직접 · db-b 1501 막힘 |
| 승격 플레이북 — 실제 db-b 배치(2026-10-08) | 스택 이름 · 볼륨 · `postgres-ko-patroni:18` · etcd systemd 를 흉내 — 두 번 실행 실패 0 |

## 시험하지 못한 것

2차 VM 위 적용(라우터 정책 경로 · MetalLB 주소 넘기기 · firewalld 와 k3s · k3s 자동 설치 폴더의 차트 설치), `argocd cluster add`, AWS 쪽(Roles Anywhere 임시 자격 · ECR · Route 53 · DRS · Object Lock 버킷에 rclone 쓰기), Gitea Actions 러너 위 파이프라인, lego 실제 발급.
