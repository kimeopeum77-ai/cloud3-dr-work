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

variable "people_pgp_key_file" {
  description = "팀원 임시 비밀번호를 암호화할 PGP 공개키 파일(이 폴더 기준, base64 — gpg --export | base64 -w0). null 이면 콘솔 로그인을 만들지 않는다"
  type        = string
  default     = null
}

variable "people" {
  description = "팀원 IAM 사용자 이름 — 로그인하면 바로 읽기(MFA 필수). 기본은 만들지 않음(관리자는 계정 소유자)"
  type        = list(string)
  default     = []
}
