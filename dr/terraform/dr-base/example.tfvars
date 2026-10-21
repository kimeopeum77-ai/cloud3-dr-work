profile             = "dr"
ca_cert_file        = "~/netseg-ca/ca.crt"
onprem_egress_cidrs = ["<온프레미스 바깥 주소>/32"]      # gw 에서 curl -s https://checkip.amazonaws.com 결과
alert_email         = "nubeit@googlegroups.com" # 팀 Google 그룹(외부 게시 허용) — SNS 확인 메일은 한 사람만 확인
kms_admin_users     = ["<키 관리자 IAM 사용자>"]       # bootstrap-dr people 중 — 자기 사용자 + MFA 로만 맡는다(dr-admin 역할로는 못 맡는다)
# account_id = "<DR 계정 12자리>" # 넣으면 다른 계정에는 적용을 거부한다(선택)
