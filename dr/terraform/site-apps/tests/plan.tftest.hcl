mock_provider "aws" {
  mock_data "aws_eks_cluster" {
    defaults = {
      endpoint              = "https://example.eks.amazonaws.com"
      certificate_authority = [{ data = "dGVzdA==" }]
    }
  }
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
  mock_data "aws_iam_role" { defaults = { arn = "arn:aws:iam::111111111111:role/dr-kyverno-ecr-read" } }
  mock_data "aws_lb_target_group" { defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111111111111:targetgroup/dr-x/abc" } }
}
mock_provider "helm" {}
mock_provider "kubernetes" {}
run "plan" {
  command = plan
  assert {
    condition     = helm_release.argocd.version == "10.10.0" && helm_release.kyverno.version == "3.9.1"
    error_message = "온프레미스와 같은 판"
  }
  assert {
    condition     = length(local.apps) == 11 && local.apps["compweb-dr"].images[0] == "gitea.nube.it.kr/web/compweb=111111111111.dkr.ecr.ap-northeast-2.amazonaws.com/compweb"
    error_message = "DR 앱 열하나(Mattermost 포함) · 점검 웹 이미지는 ECR"
  }
  assert {
    condition     = length(kubernetes_manifest.tgb) == 5
    error_message = "TargetGroupBinding 다섯"
  }
  assert {
    condition     = length(kubernetes_secret_v1.gitops_repo) == 0
    error_message = "토큰이 없으면 저장소 비밀을 만들지 않는다"
  }
}
