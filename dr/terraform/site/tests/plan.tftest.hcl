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
    condition     = length(aws_lb_target_group.app) == 2
    error_message = "대상 그룹 둘"
  }
}
run "plan_disaster" {
  command   = plan
  variables {
    dns_switched      = true
    waf_enabled       = true
    cleanroom_enabled = true
  }
  assert {
    condition     = length(aws_route53_record.app) == 2 && length(aws_wafv2_web_acl.this) == 1 && length(module.cleanroom) == 1
    error_message = "재해 때 켜진다"
  }
}
