# 복구 클러스터 위의 것 — site 다음에 적용한다
# Kyverno 를 먼저(서명 없는 이미지는 실패 시 거부) → Argo CD(온프레미스와 같은 차트 · 같은 판 · 같은 값) → 뿌리 앱
# 서비스는 replicas 0 으로 들어오고, 비밀 값 앱은 자동 동기화가 없다(재해 선언 때 B-13 이 켠다)

resource "helm_release" "kyverno" {
  name             = "kyverno"
  repository       = "https://kyverno.github.io/kyverno"
  chart            = "kyverno"
  version          = "3.9.1"
  namespace        = "kyverno"
  create_namespace = true
  wait             = true
  values = [yamlencode({
    global              = { image = { registry = "ghcr.io" } }
    test                = { image = { registry = "ghcr.io" } }
    webhooksCleanup     = { enabled = false }
    admissionController = { replicas = 1 }
    # 보고 컨트롤러 — 온프레미스와 같은 값(기본 64Mi/128Mi 는 상한 가까이 쓴다, 2026-10-28)
    reportsController    = { resources = { requests = { memory = "128Mi" }, limits = { memory = "256Mi" } } }
    backgroundController = { resources = { requests = { memory = "128Mi" }, limits = { memory = "256Mi" } } } # 온프레미스와 같은 값(ITAM 121Mi · 94%, 2026-10-28)
    features             = { forceFailurePolicyIgnore = { enabled = false } }                                 # 실패 시 거부(Fail)
  })]
  depends_on = [aws_eks_pod_identity_association.kyverno] # 파드가 뜰 때 자격이 주입되도록 연결을 먼저
}

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.10.0"
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  depends_on       = [helm_release.kyverno]
  # 온프레미스 허브(sec-1 의 argocd.yaml)와 같은 값. 허브의 Application 건강 검사(Lua)는 넣지 않는다:
  # 여기서는 argocd-apps 차트가 앱을 바로 만들어 root 앱의 웨이브가 없다
  values = [yamlencode({
    dex   = { enabled = false }
    redis = { image = { repository = "docker.io/library/redis" } }
    configs = {
      cm     = { "kustomize.buildOptions" = "--enable-alpha-plugins --enable-exec" } # 화면은 열지 않는다 — CLI(--core)만
      params = { "server.insecure" = true }
    }
    repoServer = {
      env = [
        { name = "XDG_CONFIG_HOME", value = "/.config" },
        { name = "SOPS_AGE_KEY_FILE", value = "/.config/sops/age/keys.txt" },
      ]
      volumes = [
        { name = "custom-tools", emptyDir = {} },
        { name = "sops-age", secret = { secretName = "sops-age", optional = true } }, # 키는 재해 선언 때
      ]
      # ksops 이미지(viaductoss/ksops:v4.5.1)에는 셸이 없어 cp 를 못 한다(2026-11-05 훈련에서 Init:RunContainerError).
      # 온프레미스 허브(sec.yml ksops_build)와 같은 공식 배포본을 체크섬으로 확인해 받는다. 배포본에는 ksops 만 있고
      # kustomize 는 Argo CD 이미지에 든 것을 그대로 쓴다(허브와 같다)
      initContainers = [{
        name    = "install-ksops"
        image   = "docker.io/curlimages/curl:8.11.1"
        command = ["/bin/sh", "-c"]
        args = [join(" && ", [
          "curl -fsSL --retry 5 -o /tmp/ksops.tgz ${local.ksops.url}",
          "echo '${local.ksops.sha256}  /tmp/ksops.tgz' | sha256sum -c -",
          "tar -xzf /tmp/ksops.tgz -C /custom-tools ksops",
          "chmod 755 /custom-tools/ksops",
        ])]
        volumeMounts = [{ mountPath = "/custom-tools", name = "custom-tools" }]
      }]
      volumeMounts = [
        { mountPath = "/usr/local/bin/ksops", name = "custom-tools", subPath = "ksops" },
        { mountPath = "/.config/sops/age", name = "sops-age" },
      ]
    }
  })]
}

# ksops 공식 배포본 — 온프레미스 허브(infra sec.yml ksops_build)와 같은 값(체크섬은 배포처 checksums.txt 와 같다)
locals {
  ksops = {
    url    = "https://github.com/viaduct-ai/kustomize-sops/releases/download/v4.5.1/ksops_4.5.1_Linux_x86_64.tar.gz"
    sha256 = "9641e03a301bf2fc4b98d0e837a0351e1ca443ecd7a68b25e6af2149fbb2ef30"
  }
}

# DR 앱 — Argo CD 공식 argocd-apps 차트로 만든다. 이미지 주소(ECR, 계정 번호)를 git 에 두지 않으려고 여기서 바꾼다
data "aws_caller_identity" "me" {}

locals {
  ecr  = "${data.aws_caller_identity.me.account_id}.dkr.ecr.${var.region}.amazonaws.com"
  auto = { automated = { prune = true, selfHeal = true }, syncOptions = ["CreateNamespace=true"] }
  # 이미지 바꾸기 이름은 온프레미스 겹(compweb/kustomization.yaml)이 바꾼 뒤의 이름(gitea.nube.it.kr/web/compweb)이어야 한다 —
  # "compweb" 으로 두면 겹이 이미 이름을 바꿔 맞지 않아 Gitea 주소가 남는다(2026-11-05 훈련: Kyverno 가 gitea 에 닿지 못해 거부). 판 · 다이제스트는 겹의 것을 그대로 쓴다
  apps = {
    policies-dr   = { path = "policies", ns = "kyverno", wave = "0", sync = local.auto }
    keycloak-dr   = { path = "dr/keycloak", ns = "keycloak", wave = "1", sync = local.auto }
    compweb-dr    = { path = "dr/compweb", ns = "compweb", wave = "1", sync = local.auto, images = ["gitea.nube.it.kr/web/compweb=${local.ecr}/compweb"] }
    glpi-dr       = { path = "dr/glpi", ns = "glpi", wave = "1", sync = local.auto }
    netbox-dr     = { path = "dr/netbox", ns = "netbox", wave = "1", sync = local.auto }
    mattermost-dr = { path = "dr/mattermost", ns = "mattermost", wave = "1", sync = local.auto }
    # 비밀 값 — 자동 동기화 없음. 재해 선언 때 SOPS 키를 넣고 손으로 동기화한다
    keycloak-secrets-dr   = { path = "keycloak-secrets", ns = "keycloak", wave = "0", sync = { syncOptions = ["CreateNamespace=true"] } }
    compweb-secrets-dr    = { path = "compweb-secrets", ns = "compweb", wave = "0", sync = { syncOptions = ["CreateNamespace=true"] } }
    glpi-secrets-dr       = { path = "glpi-secrets", ns = "glpi", wave = "0", sync = { syncOptions = ["CreateNamespace=true"] } }
    netbox-secrets-dr     = { path = "netbox-secrets", ns = "netbox", wave = "0", sync = { syncOptions = ["CreateNamespace=true"] } }
    mattermost-secrets-dr = { path = "mattermost-secrets", ns = "mattermost", wave = "0", sync = { syncOptions = ["CreateNamespace=true"] } } # gitops mattermost-secrets(mattermost-db: datasource) — 아직 없다
  }
}

resource "helm_release" "apps" {
  name       = "argocd-apps"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.6"
  namespace  = "argocd"
  depends_on = [helm_release.argocd, kubernetes_secret_v1.gitops_repo]
  values = [yamlencode({
    applications = { for k, a in local.apps : k => {
      namespace   = "argocd"
      project     = "default"
      annotations = { "argocd.argoproj.io/sync-wave" = a.wave }
      source = merge({ repoURL = var.gitops_repo_url, targetRevision = "main", path = a.path },
      try({ kustomize = { images = a.images } }, {}))
      destination = { server = "https://kubernetes.default.svc", namespace = a.ns }
      syncPolicy  = a.sync
    } }
  })]
}

# Kyverno 가 ECR 에서 서명을 읽는다 — EKS Pod Identity(역할은 dr-base)
data "aws_iam_role" "kyverno" { name = "dr-kyverno-ecr-read" }

resource "aws_eks_pod_identity_association" "kyverno" {
  cluster_name    = "nube-dr"
  namespace       = "kyverno"
  service_account = "kyverno-admission-controller"
  role_arn        = data.aws_iam_role.kyverno.arn
}

# ── ALB 대상 그룹 ↔ 서비스(TargetGroupBinding) — 대상 그룹은 site 가 만든 것을 이름으로 찾는다(ARN 을 git 에 두지 않는다)
data "aws_lb_target_group" "app" {
  for_each = var.bindings
  name     = "dr-${each.key}"
}

# Kyverno 에 기댄다(depends_on) — destroy 때 이것들을 먼저 지우고 Kyverno 를 마지막에 지운다.
# Kyverno 웹훅은 실패 시 거부(Fail)라, Kyverno 가 먼저 사라지면 남은 웹훅이 이름공간 · TGB 지우기를 막는다
resource "kubernetes_namespace_v1" "app" {
  for_each = toset([for b in var.bindings : b.namespace])
  metadata { name = each.value }
  lifecycle { ignore_changes = [metadata[0].labels, metadata[0].annotations] }
  depends_on = [helm_release.kyverno]
}

resource "kubernetes_manifest" "tgb" {
  for_each = var.bindings
  manifest = {
    apiVersion = "eks.amazonaws.com/v1"
    kind       = "TargetGroupBinding"
    metadata   = { name = each.key, namespace = each.value.namespace }
    spec = {
      targetGroupARN = data.aws_lb_target_group.app[each.key].arn
      targetType     = "ip"
      serviceRef     = { name = each.value.service, port = each.value.port }
    }
  }
  depends_on = [kubernetes_namespace_v1.app, helm_release.kyverno]
}

# GitOps 저장소가 비공개일 때만 — Argo CD 저장소 비밀(토큰은 Actions 비밀 GITOPS_TOKEN → TF_VAR_gitops_repo_token).
# 토큰은 state(암호화된 S3)에 남는다 — 저장소 읽기 전용 · 기한 있는 fine-grained 토큰을 쓴다
resource "kubernetes_secret_v1" "gitops_repo" {
  count = nonsensitive(try(length(var.gitops_repo_token), 0)) > 0 ? 1 : 0 # 비밀이 없으면 Actions 는 빈 문자열을 준다
  metadata {
    name      = "gitops-repo"
    namespace = "argocd"
    labels    = { "argocd.argoproj.io/secret-type" = "repository" }
  }
  data = {
    type     = "git"
    url      = var.gitops_repo_url
    username = "x-access-token"
    password = var.gitops_repo_token
  }
  depends_on = [helm_release.argocd]
}
