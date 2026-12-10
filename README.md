# cloud3-dr-work — 재해 복구 작업 사본

클라우드 세션에서 문서 · 코드 검토를 하려고 올린 작업 사본이다. 원본은 로컬 cloud3-lab.

| 폴더 | 무엇 |
|---|---|
| `onprem/` | 온프레미스 설정 파일 |
| `dr/` | Terraform · Packer |
| `docs/` | README 그림과 그림을 만드는 스크립트 |

문서(설계 · 절차 · 진행표 · 확정 이력)는 이 저장소에 두지 않는다 — NUBE IT 기술문서 사이트(nube_it)에만 쓴다.

규칙: 실제 서버 · AWS 에 닿는 작업 금지, 비밀 값은 넣지 않는다(자리표시자만).

## 구성

![재해 복구 구성도](docs/images/dr-architecture.png)

온프레미스 DB 서버(db-b)는 두 길로 AWS 에 사본을 남긴다. 하나는 DRS 에이전트의 블록 복제로, DR 전용 계정의 스테이징 VPC 에 늘 따라가는 사본이다. 다른 하나는 암호화한 덤프로, 백업 · 감사 계정의 덤프 버킷에 Object Lock 을 걸어 둔다. 백업 · 감사 계정은 DR 계정과 나뉘어 있어서, DR 계정의 권한으로는 덤프와 감사 기록을 지울 수 없다.

평소에는 DR 전용 계정에 KMS 키 · DRS 복제 설정 · ECR · 공개 영역만 켜 둔다. 재해나 훈련 때 GitHub Actions 가 OIDC 역할로 복구 사이트를 세운다. 복구 VPC 에 EKS Auto Mode 를 세우고, Argo CD 가 GitOps 사본에서 DR 앱 다섯 개를 받아 배포한다. DB 는 DRS 가 복제본에서 기동한 복구 DB 서버를 쓴다. 이름을 공개 영역에서 ALB 로 바꾸면 사용자가 복구 사이트로 들어온다. 훈련이 끝나면 그날 복구 사이트를 지운다.

## Terraform 루트 순서

```mermaid
flowchart LR
  subgraph 사람["관리자 PC — 한 번, 바꿀 때만"]
    B1["1 bootstrap-dr<br/>state 버킷 · OIDC 역할"] --> B2["2 backup<br/>덤프 · 감사 버킷"] --> B3["3 dr-base<br/>KMS · DRS · ECR · 공개 영역"]
  end
  subgraph CI["GitHub Actions — 재해 · 훈련 때"]
    S4["4 site<br/>복구 VPC · EKS · ALB"] --> S5["5 site-apps<br/>Argo CD · Kyverno · DR 앱"]
  end
  B3 --> S4
```

1 ~ 3 은 IAM · KMS · DRS · 백업 계정을 다루므로 CI 에 쓰기 권한을 주지 않는다. bootstrap-dr · dr-base 는 CI 가 PR 에서 plan 을 만들고 사람이 그 plan 을 관리자 PC 에서 적용하며, backup 은 GitHub 가 백업 계정에 닿지 않도록 관리자 PC 에서 plan 과 적용을 모두 한다. 4 · 5 는 GitHub Actions 가 세우고, 지울 때도 수동 실행(destroy)으로 지운다. 자세한 내용은 [dr/terraform/README.md](dr/terraform/README.md) 에 있다.
