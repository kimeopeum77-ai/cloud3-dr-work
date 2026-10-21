variable "ca_cert_file" {
  description = "온프레미스 CA 공개 인증서(B-3 의 ca.crt) 경로"
  type        = string
}

variable "onprem_egress_cidrs" {
  description = "온프레미스가 바깥에서 보이는 공인 주소(박승훈 라우터 masquerade) — DRS 1500 을 이 주소에서만 받는다"
  type        = list(string)
}

variable "alert_email" {
  type = string
}

variable "kms_admin_users" {
  description = "kms-key-admin 역할을 맡을 IAM 사용자 이름(bootstrap-dr 의 people 중) — 자기 사용자 + MFA 로만 맡는다. dr-admin 역할 세션으로는 못 맡는다"
  type        = list(string)
  validation {
    condition     = length(var.kms_admin_users) >= 1
    error_message = "키 관리자를 한 명 이상 정한다."
  }
}
