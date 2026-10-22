variable "kubernetes_version" {
  description = "EKS 판 — 온프레미스 k3s 와 같은 부(minor)로. null 이면 AWS 기본"
  type        = string
  default     = null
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
