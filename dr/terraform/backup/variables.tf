variable "dr_account_id" {
  description = "DR 전용 계정 번호 — 그 계정의 CloudTrail 이 감사 버킷에 쓰게 한다(코드에 쓰지 않고 tfvars 로)"
  type        = string
}

variable "ca_cert_file" {
  description = "온프레미스 CA 공개 인증서(B-3 의 ca.crt) 경로"
  type        = string
}

variable "alert_email" {
  type = string
}

variable "lock_mode" {
  type    = string
  default = "GOVERNANCE"
  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.lock_mode)
    error_message = "GOVERNANCE(시험) 또는 COMPLIANCE(최종 시연)."
  }
}

variable "lock_days" {
  type    = number
  default = 30
}

variable "restore_read_enabled" {
  description = "되돌리기 읽기 역할 — 되돌리기 기간에만 true(5명 중 3명 승인)"
  type        = bool
  default     = false
}

variable "people" {
  description = "IAM 사용자 이름(사람마다)"
  type        = list(string)
  default     = ["munjinjung", "sondooyoung", "kangsungwon", "parkseunghoon", "limsunghwan"]
}
