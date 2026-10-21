# dr-base(DR 전용 계정) 실제 값 — 2026-10-21. 비밀 값 없음
# 쓰는 법: cd dr/terraform/dr-base && terraform init -backend-config="profile=dr" && terraform plan -var-file ../env/dr-base.tfvars
# backup 을 먼저 적용한다 — CloudTrail · 흐름 로그가 백업 · 감사 계정 버킷에 쓰려면 그 버킷 정책이 먼저 있어야 한다
profile             = "dr"
account_id          = "<DR 계정 ID>"            # 다른 계정에는 적용 거부(allowed_account_ids)
ca_cert_file        = "~/netseg-ca/ca.crt"      # 온프레미스 CA 공개 인증서(B-3, 2026-10-21 발급)
onprem_egress_cidrs = ["<온프레미스 출구 IP>/32"]    # 온프레미스 바깥 주소 — 실습망 출구(rt-itam · 관리자 PC 에서 확인, gw 에서 재확인)
alert_email         = "nubeit@googlegroups.com" # 팀 Google 그룹
kms_admin_users     = ["kms-key-admin"]         # KMS 키 관리(B-9 손두영) — IAM 사용자(같은 이름의 역할과 별개) + MFA
