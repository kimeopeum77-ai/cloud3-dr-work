variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "profile" {
  description = "관리자 PC 의 AWS CLI 프로필(dr · bk). GitHub Actions 에서는 null — OIDC 역할 자격을 쓴다"
  type        = string
  default     = null
}
