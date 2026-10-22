variable "gitops_repo_url" {
  description = "GitHub 사본(Gitea netseg/gitops 의 푸시 미러, 비공개 — GITOPS_TOKEN 필요) — DR 앱이 이 저장소를 본다"
  type        = string
  default     = "https://github.com/kimeopeum77-ai/Gitops.git"
}

variable "bindings" {
  description = "대상 그룹(site 의 dr-<키>) → 서비스"
  type = map(object({
    namespace = string
    service   = string
    port      = number
  }))
  default = {
    keycloak = { namespace = "keycloak", service = "keycloak", port = 8080 }
    web      = { namespace = "compweb", service = "compweb", port = 4180 }
  }
}

variable "gitops_repo_token" {
  description = "GitOps 저장소가 비공개일 때만 — 읽기 전용 토큰(Actions 비밀 GITOPS_TOKEN). 공개면 null"
  type        = string
  default     = null
  sensitive   = true
}
