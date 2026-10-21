# bootstrap-dr 의 state — 처음 한 번은 이 파일 없이(로컬 state) 적용한 뒤 S3 로 옮겼다(2026-10-21)
terraform {
  backend "s3" {
    bucket       = "nube-it-kr-dr-tfstate"
    key          = "bootstrap-dr/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
