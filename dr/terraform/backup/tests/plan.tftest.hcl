mock_provider "aws" {
  mock_data "aws_caller_identity" { defaults = { account_id = "222222222222" } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
}
variables {
  dr_account_id = "111111111111"
  ca_cert_file  = "tests/test-ca.crt"
  alert_email   = "dr@example.com"
}
run "plan_default" {
  command = plan
  assert {
    condition     = length(aws_iam_role.restore_read) == 0
    error_message = "되돌리기 읽기 역할은 평소 없다"
  }
  assert {
    condition     = aws_s3_bucket_object_lock_configuration.dump.rule[0].default_retention[0].mode == "GOVERNANCE"
    error_message = "기본 보관 거버넌스"
  }
  assert {
    condition     = aws_iam_role.sec_backup.name == "sec-backup-put" && aws_iam_user.longhorn_backup.name == "longhorn-backup"
    error_message = "온프레미스 재구축 백업 역할 두 개(17장)"
  }
  assert {
    condition     = one([for r in aws_s3_bucket_lifecycle_configuration.dump.rule : r if r.id == "images-keep"]).noncurrent_version_expiration[0].noncurrent_days == 31
    error_message = "재구축 이미지는 지금 판을 두고, 덮인 지난 판만 보관 기간 뒤 지운다"
  }
}
run "plan_restore" {
  command = plan
  variables { restore_read_enabled = true }
  assert {
    condition     = length(aws_iam_role.restore_read) == 1
    error_message = "켜면 생긴다"
  }
}
