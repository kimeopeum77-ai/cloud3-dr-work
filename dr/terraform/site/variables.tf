variable "kubernetes_version" {
  description = "EKS 판 — 온프레미스 k3s 와 같은 부(minor). 지정하지 않으면(null) 만들 때의 AWS 기본 판이 되어 온프레미스와 어긋나므로 받지 않는다"
  type        = string
  default     = "1.36" # 온프레미스 k3s 1.36. EKS 표준 지원은 2027-08-02 까지(AWS 판 수명 표, 2026-10-31 확인)
  validation {
    condition     = can(regex("^1\\.[0-9]+$", var.kubernetes_version))
    error_message = "부 판까지만 적는다(예: 1.36)."
  }
}

variable "admin_cidrs" {
  description = "관리 대역 — EKS API · Keycloak /admin. D-10 의 대체 접속 대역 표"
  type        = list(string)
  validation {
    # /admin 허용 규칙은 3개씩 우선순위 10 ~ 19 에 담는다(20 은 거부 규칙). EKS 공개 접근 대역은 40개까지
    condition     = length(var.admin_cidrs) >= 1 && length(var.admin_cidrs) <= 30
    error_message = "admin_cidrs 는 1 ~ 30 개"
  }
}

variable "ci_runner_cidrs" {
  description = "EKS API 를 잠깐 열어 줄 GitHub 호스트 러너의 /32 — 워크플로가 실행 때만 넣는다. 사람은 비운다"
  type        = list(string)
  default     = []
}

variable "allowed_cidrs" {
  description = "사용자 접속 허용 대역(ALB 443). 재해 때 D-11 이 바꾼다"
  type        = list(string)
}

variable "eks_admin_principal_arns" {
  description = "kubectl 관리자를 줄 IAM 주체 ARN(사람 — 예: 계정 소유자 사용자). 비우면 클러스터를 만든 gh-dr-apply 만"
  type        = list(string)
  default     = []
}

variable "eks_viewer_users" {
  description = "EKS 읽기 전용(AmazonEKSViewPolicy — Secret 내용 제외)을 줄 팀원 — 이 계정의 IAM 사용자 이름(bootstrap-dr people)"
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for u in var.eks_viewer_users : can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", u))])
    error_message = "IAM 사용자 이름만(ARN 이 아니다)"
  }
}

variable "apps" {
  description = "ALB 로 내놓는 앱 — 이름(host) · 파드 포트 · 상태 확인"
  type = map(object({
    host        = string
    port        = number
    health_path = string
    health_port = optional(number)
  }))
  default = {
    keycloak = { host = "keycloak", port = 8080, health_path = "/health/ready", health_port = 9000 }
    web      = { host = "web", port = 4180, health_path = "/health" }
    glpi     = { host = "glpi", port = 80, health_path = "/status.php" } # GLPI · DB 상태(JSON) — 200
    # NetBox 는 Host 가 ALLOWED_HOSTS 에 없으면 400 — 상태 검사의 Host 는 파드 주소라 configuration.py 가 POD_IP 를 더한다(gitops dr/netbox)
    netbox = { host = "netbox", port = 8080, health_path = "/login/" }
    # Mattermost — 인증 없이 200 을 주는 상태 확인(api/v4/system/ping)
    mattermost = { host = "mattermost", port = 8065, health_path = "/api/v4/system/ping" }
  }
}

variable "waf_enabled" {
  type    = bool
  default = false
}

variable "dns_switched" {
  description = "true 면 공개 영역의 앱 이름을 ALB 로(D-11). 평소 false"
  type        = bool
  default     = false
}

variable "cleanroom_enabled" {
  description = "침해 모드(3.1)일 때만 true"
  type        = bool
  default     = false
}
