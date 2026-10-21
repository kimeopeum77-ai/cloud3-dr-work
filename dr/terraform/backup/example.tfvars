profile              = "bk"
dr_account_id        = "<DR 계정 12자리>"
ca_cert_file         = "~/netseg-ca/ca.crt"
alert_email          = "nubeit@googlegroups.com" # 팀 Google 그룹(외부 게시 허용) — SNS 확인 메일은 한 사람만 확인
lock_mode            = "GOVERNANCE"              # 최종 시연 때 COMPLIANCE
restore_read_enabled = false                     # 되돌리기 기간에만 true(5명 중 3명 승인)
# account_id = "<백업 · 감사 계정 12자리>" # 넣으면 다른 계정에는 적용을 거부한다(선택)
