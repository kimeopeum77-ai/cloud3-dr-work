variable "state_bucket" {
  description = "Terraform state S3 버킷 이름"
  type        = string
  default     = "nube-it-kr-dr-tfstate"
}

variable "github_org" {
  type    = string
  default = "nube-dr"
}

variable "tf_repo" {
  description = "이 Terraform 의 GitHub 사본 저장소"
  type        = string
  default     = "dr-terraform"
}

variable "image_repo" {
  description = "골든 이미지(Packer) 저장소"
  type        = string
  default     = "golden-image"
}

variable "budget_limit_usd" {
  type    = number
  default = 150
}

variable "alert_email" {
  description = "예산 · 경보 메일 받는 주소(팀 공용)"
  type        = string
}

variable "people" {
  description = "IAM 사용자 이름(사람마다)"
  type        = list(string)
  default     = ["munjinjung", "sondooyoung", "kangsungwon", "parkseunghoon", "limsunghwan"]
}
