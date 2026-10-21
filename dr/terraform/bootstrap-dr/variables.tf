variable "state_bucket" {
  description = "Terraform state S3 버킷 이름"
  type        = string
  default     = "nube-it-kr-dr-tfstate"
}

variable "github_org" {
  description = "GitHub 계정(조직) — OIDC 신뢰의 sub 에 들어간다"
  type        = string
  default     = "kimeopeum77-ai"
}

variable "tf_repo" {
  description = "이 Terraform 이 든 GitHub 저장소(모노레포 — 워크플로는 루트 .github/workflows/dr-site.yml)"
  type        = string
  default     = "cloud3-dr-work"
}

variable "image_repo" {
  description = "골든 이미지(Packer) 저장소 — 같은 모노레포(루트 .github/workflows/dr-image.yml)"
  type        = string
  default     = "cloud3-dr-work"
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
