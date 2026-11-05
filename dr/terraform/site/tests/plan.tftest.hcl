mock_provider "aws" {
  mock_data "aws_region" { defaults = { region = "ap-northeast-2", name = "ap-northeast-2" } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
  mock_data "aws_iam_role" { defaults = { arn = "arn:aws:iam::111111111111:role/x" } }
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111", arn = "arn:aws:sts::111111111111:assumed-role/gh-dr-apply/ci" } }
  mock_data "aws_iam_session_context" { defaults = { issuer_arn = "arn:aws:iam::111111111111:role/gh-dr-apply" } }
  mock_data "aws_partition" { defaults = { partition = "aws", dns_suffix = "amazonaws.com" } }
  mock_data "aws_availability_zones" { defaults = { names = ["ap-northeast-2a", "ap-northeast-2c"] } }
}
mock_provider "tls" {}
mock_provider "time" {}
mock_provider "cloudinit" {}
mock_provider "null" {}
variables {
  admin_cidrs   = ["203.0.113.10/32"]
  allowed_cidrs = ["198.51.100.0/24"]
}
run "plan_cold" {
  command = plan
  assert {
    condition     = length(aws_route53_record.app) == 0 && length(aws_wafv2_web_acl.this) == 0 && length(module.cleanroom) == 0
    error_message = "평소에는 이름 전환 · WAF · 클린룸이 없다"
  }
  assert {
    condition     = length(aws_lb_target_group.app) == 5
    error_message = "대상 그룹 넷"
  }
  assert {
    condition     = alltrue([for t in aws_lb_target_group.app : !contains(keys(coalesce(t.tags, {})), "eks:eks-cluster-name")])
    error_message = "Terraform 이 만든 대상 그룹에는 Auto Mode 소유 태그를 붙이지 않는다"
  }
  assert {
    condition     = module.eks.oidc_provider_arn == null
    error_message = "IRSA(OIDC 공급자 — IAM 쓰기)는 만들지 않는다"
  }
  assert {
    condition     = module.vpc.vpc_flow_log_destination_type == "s3"
    error_message = "복구 VPC 흐름 로그는 감사 버킷(S3)으로"
  }
}
run "plan_disaster" {
  command = plan
  variables {
    dns_switched      = true
    waf_enabled       = true
    cleanroom_enabled = true
  }
  assert {
    condition     = length(aws_route53_record.app) == 5 && length(aws_wafv2_web_acl.this) == 1 && length(module.cleanroom) == 1
    error_message = "재해 때 켜진다"
  }
}
run "plan_viewers" {
  command = plan
  variables {
    eks_viewer_users = ["sdy"]
  }
  assert {
    condition     = contains(keys(module.eks.access_policy_associations), "view-sdy_view") && module.eks.access_policy_associations["view-sdy_view"].policy_arn == "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
    error_message = "sdy 는 읽기 전용(AmazonEKSViewPolicy) — 관리자 정책이 아니다"
  }
}
run "plan_bad_viewer" {
  command = plan
  variables {
    eks_viewer_users = ["arn:aws:iam::123456789012:user/sdy"]
  }
  expect_failures = [var.eks_viewer_users]
}
run "plan_many_admins" {
  command = plan
  variables {
    admin_cidrs     = ["203.0.113.1/32", "203.0.113.2/32", "203.0.113.3/32", "203.0.113.4/32", "203.0.113.5/32", "203.0.113.6/32", "203.0.113.7/32"]
    ci_runner_cidrs = ["192.0.2.10/32"]
  }
  assert {
    condition     = length(aws_lb_listener_rule.admin_allow) == 3 && alltrue([for r in aws_lb_listener_rule.admin_allow : r.priority < 20])
    error_message = "관리 대역 일곱은 /admin 허용 규칙 셋(우선순위 10 ~ 12)"
  }
  assert {
    condition     = !contains(flatten([for i in aws_security_group.alb.ingress : i.cidr_blocks]), "192.0.2.10/32")
    error_message = "러너 /32 는 EKS API 에만 — ALB 에는 열지 않는다"
  }
}
