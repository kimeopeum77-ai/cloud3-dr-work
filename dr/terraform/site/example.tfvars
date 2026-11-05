# GitHub Actions 에서는 profile 을 비운다(OIDC 역할). 관리자 PC 에서 plan 만 볼 때 profile = "dr"(-lock=false)
admin_cidrs              = ["<관리자 대역>/32"] # D-10 대체 접속 대역 표
allowed_cidrs            = ["<사용자 대역>/24"]
eks_admin_principal_arns = []     # 사람 kubectl — 예: ["arn:aws:iam::<DR 계정>:user/<소유자>"]
eks_viewer_users         = []     # 팀원 읽기 전용(AmazonEKSViewPolicy) — IAM 사용자 이름, 예: ["sdy"]
kubernetes_version       = "1.36" # 온프레미스 k3s 와 같은 부(minor) — 온프레미스를 올리면 함께 올린다
dns_switched             = false  # D-11 에서 true
waf_enabled              = false
cleanroom_enabled        = false # 침해 모드에서 true
# account_id = "<DR 계정 12자리>" # 넣으면 다른 계정에는 적용을 거부한다(선택)
