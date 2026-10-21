mock_provider "aws" {
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
  mock_data "aws_region" { defaults = { region = "ap-northeast-2", name = "ap-northeast-2" } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
  mock_data "aws_availability_zones" { defaults = { names = ["ap-northeast-2a", "ap-northeast-2c"] } }
}
variables {
  ca_cert_file        = "tests/test-ca.crt"
  onprem_egress_cidrs = ["203.0.113.10/32"]
  alert_email         = "dr@example.com"
  kms_admin_users     = ["munjinjung"]
}
run "plan" {
  command = plan
  assert {
    condition     = length(aws_drs_replication_configuration_template.this.pit_policy) == 3
    error_message = "시점 정책 셋"
  }
  assert {
    condition     = length(aws_iam_role.ra) == 4
    error_message = "Roles Anywhere 역할 넷"
  }
  assert {
    condition     = aws_iam_role_policy.gh_apply_protect_public_zone.role == "gh-dr-apply"
    error_message = "공개 영역 지우기 거부는 GitHub apply 역할에"
  }
  assert {
    condition     = module.staging_vpc.vpc_flow_log_destination_type == "s3"
    error_message = "스테이징 VPC 흐름 로그는 감사 버킷(S3)으로"
  }
}
