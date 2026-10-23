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
  description = "kms-key-admin 역할을 맡을 IAM 사용자 이름 — 자기 사용자 + MFA 로만 맡는다. 계정 관리자 세션으로는 못 맡는다"
  type        = list(string)
  validation {
    condition     = length(var.kms_admin_users) >= 1
    error_message = "키 관리자를 한 명 이상 정한다."
  }
}

variable "sunset_at" {
  description = "프로젝트 종료 시각(KST, YYYY-MM-DDTHH:MM:SS) — 이 시각에 DRS 복제를 끊고 전체 삭제를 메일로 알린다. 이틀 전에 미리 알림(sunset.tf)"
  type        = string
  default     = "2026-11-09T18:00:00"
  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}$", var.sunset_at))
    error_message = "YYYY-MM-DDTHH:MM:SS(KST) 형식으로 쓴다."
  }
}
