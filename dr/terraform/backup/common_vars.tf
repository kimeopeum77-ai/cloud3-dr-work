variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "profile" {
  description = "관리자 PC 의 AWS CLI 프로필(dr · bk). GitHub Actions 에서는 null — OIDC 역할 자격을 쓴다"
  type        = string
  default     = null
}

variable "account_id" {
  description = "대상 백업 · 감사 계정 ID (지정 시 다른 계정이면 apply 거부)"
  type        = string
  default     = null
}
