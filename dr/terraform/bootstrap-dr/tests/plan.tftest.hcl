mock_provider "aws" {
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
}
variables { alert_email = "dr@example.com" }
run "plan" {
  command = plan
  assert {
    condition     = aws_s3_bucket.state.bucket == "nube-it-kr-dr-tfstate"
    error_message = "state 버킷 이름"
  }
  assert {
    condition     = length(aws_budgets_budget.monthly.notification) == 3
    error_message = "예산 알림 셋"
  }
}
