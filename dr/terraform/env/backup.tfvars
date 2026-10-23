# backup(백업 · 감사 계정) 실제 값 — 2026-10-21. 비밀 값 없음
# 쓰는 법: cd dr/terraform/backup && terraform init -backend-config="profile=dr" && terraform plan -var-file ../env/backup.tfvars
profile              = "bk"                      # 백업 · 감사 계정 로그인 프로필(aws login --profile bk)
dr_account_id        = "<DR 계정 ID>"            # DR 전용 계정 — 그 계정의 CloudTrail · 흐름 로그 쓰기를 허용
ca_cert_file         = "~/netseg-ca/ca.crt"      # 온프레미스 CA 공개 인증서(B-3, 2026-10-21 발급)
alert_email          = "nubeit@googlegroups.com" # 팀 Google 그룹
lock_mode            = "GOVERNANCE"              # COMPLIANCE 로 바꾸지 않는다 — 2026-11-09 프로젝트 종료 때 지워야 한다(COMPLIANCE 면 보존 기간 동안 아무도 못 지운다, dr/teardown.sh)
restore_read_enabled = false                     # 되돌리기 기간에만 true(5명 중 3명 승인)
