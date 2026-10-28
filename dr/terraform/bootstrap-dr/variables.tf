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

# 저장소의 OIDC sub 는 변경 불가 형식(use_immutable_subject)이다 — repo:<계정>@<계정 ID>/<저장소>@<저장소 ID>:…
# 이름을 바꾸거나 같은 이름을 다시 만들어도 ID 는 따라가지 않는다. 확인: gh api repos/<계정>/<저장소> -q '.owner.id, .id'
#                                                         gh api repos/<계정>/<저장소>/actions/oidc/customization/sub
variable "github_org_id" {
  description = "GitHub 계정(조직) 번호 — OIDC sub 의 <계정>@<번호>"
  type        = string
  default     = "325259197"
}

variable "tf_repo_id" {
  description = "tf_repo 의 저장소 번호"
  type        = string
  default     = "1411287653"
}

variable "image_repo_id" {
  description = "image_repo 의 저장소 번호"
  type        = string
  default     = "1411287653"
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

variable "release_signers" {
  description = "릴리스 서명 담당(3차 B-8) — ECR compweb 에 이미지 서명을 올릴 수 있는 팀원. people 에 있는 이름만"
  type        = list(string)
  default     = []
  validation {
    condition     = length(var.release_signers) == length(distinct(var.release_signers))
    error_message = "같은 이름을 두 번 적지 않는다"
  }
}
