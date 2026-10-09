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
