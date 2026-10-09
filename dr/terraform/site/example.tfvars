# GitHub Actions 에서는 profile 을 비운다(OIDC 역할). 관리자 PC 에서 plan 만 볼 때 profile = "dr-read"
admin_cidrs              = ["<관리자 대역>/32"] # D-10 대체 접속 대역 표
allowed_cidrs            = ["<사용자 대역>/24"]
eks_admin_principal_arns = []    # dr-admin 은 자동으로 들어간다
kubernetes_version       = null  # 온프레미스 k3s 와 같은 부(minor)를 고를 수 있으면 그 판
dns_switched             = false # D-11 에서 true
waf_enabled              = false
cleanroom_enabled        = false # 침해 모드에서 true
