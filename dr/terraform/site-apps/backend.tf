# state 는 DR 전용 계정의 nube-it-kr-dr-tfstate(bootstrap-dr) — 키만 루트마다 다르다. S3 기본 잠금
terraform {
  backend "s3" {
    bucket       = "nube-it-kr-dr-tfstate"
    key          = "site-apps/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
