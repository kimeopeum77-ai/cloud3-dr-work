variable "gitops_repo_url" {
  description = "GitHub 사본(Gitea netseg/gitops 의 푸시 미러) — DR 앱이 이 저장소를 본다"
  type        = string
  default     = "https://github.com/nube-dr/netseg-gitops.git"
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
