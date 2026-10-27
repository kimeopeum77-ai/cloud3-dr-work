# dr/packer — 복구 DB 서버 골든 이미지

구축 가이드 C-7 · A-12 · 3.10 이 가리키는 Packer 템플릿이다. 공식 Packer(1.16.1)와 공식 플러그인(amazon 1.8.3 · vmware 2.1.6)만 쓴다. 계정 번호는 코드에 없다 — 원본 AMI 는 Rocky 공식 배포자(`792107900819`)의 `Rocky-9-EC2-Base-9.7*` 를 이름으로 찾는다.

| 파일 | 무엇 |
|---|---|
| `golden-db.pkr.hcl` | 빌더 둘(AWS `amazon-ebs` · VMware `vmware-iso`)과 같은 설치 절차 |
| `ks.pkrtpl.hcl` | VMware 무인 설치(kickstart) — 빌드 때 `build_password` 를 넣어 내보낸다 |
| 저장소 루트 `.github/workflows/dr-image.yml` | AMI 빌드(매월 2일 03:00 KST · 손으로), 이미지 빌드 전용 역할 `gh-image-build`, AMI 최근 3개만 남김 |

## 이미지에 들어가는 것

Rocky 9.7(9.8 로 올라가지 않게 `releasever` 고정) · SELinux 끔(온프레미스 서버와 같게 — 커널 인자 `selinux=0`) · Docker CE · nfs-utils · ansible-core · 승격 플레이북(`/opt/dr-promote`), AMI 에만 SSM 에이전트. 데이터(`/var/lib/docker`)는 넣지 않는다 — 침해 모드에서 감염 전 데이터 디스크를 붙인다(A-11).

## 저장소

GitHub `kimeopeum77-ai/cloud3-dr-work`(모노레포)의 `dr/packer/` — 워크플로는 GitHub 가 읽는 저장소 루트 `.github/workflows/dr-image.yml` 이고 `dr/packer` 에서 돈다. 승격 플레이북은 템플릿 기본값(`../../onprem/infra/files/db-b/root/opt/dr-promote`)을 그대로 쓰므로 사본을 두지 않는다. 저장소 변수 `IMAGE_ROLE_ARN`(bootstrap-dr 출력 `gh_image_role_arn`) — 없으면 워크플로가 건너뛴다. 예약 실행은 기본 브랜치(main)에서만 돈다.

## 명령

```bash
packer init . && packer validate .
packer build -only='amazon-ebs.*' .                                   # AMI(보통은 워크플로가)
packer build -only='vmware-iso.*' -var build_password='<임시 비밀번호>' .   # 관리자 PC VMware Workstation
```

VMware 빌드 계정 `packer` 는 빌드 끝에 잠긴다. ISO 는 관리자 PC 에 받아 둔 경로를 `-var iso_url=file:///…` 로 주면 빠르다(sha256 은 템플릿에 고정).

## 확인한 것

- 2026-10-08 — `packer validate` 통과.
- 2026-10-27 — `golden-image` 워크플로(run 40432618961)로 AWS 빌드 성공, 11분. AMI `ami-017a2dccdde454a9a`(원본 Rocky 공식 `ami-0ed6cd3fecc849a03`, 패키지 `el9_7`). 서브넷을 지정하지 않아 DR 전용 계정의 기본 VPC 에서 임시 EC2 를 띄우고, 끝에 임시 EC2 · 키페어 · 보안 그룹을 지웠다. 처음 실행은 OIDC 신뢰의 sub 형식이 맞지 않아 역할을 맡지 못했다(#29 에서 고침).
- VMware 빌드는 하지 않았다.
