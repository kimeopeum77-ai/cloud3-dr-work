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
run "people_read_only" {
  command = plan
  variables { people = ["sdy", "psh"] }
  assert {
    condition     = length(aws_iam_user.people) == 2
    error_message = "팀원 사용자 둘"
  }
  assert {
    condition     = !strcontains(aws_iam_group_policy.people[0].policy, "sts:AssumeRole") && aws_iam_group_policy_attachment.people_read[0].policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess"
    error_message = "팀원은 역할 전환 없이 읽기 전용"
  }
  assert {
    condition     = strcontains(aws_iam_group_policy.people[0].policy, "DenyAllWithoutMFA")
    error_message = "MFA 없이는 읽기도 막는다"
  }
  assert {
    condition     = aws_iam_group_policy_attachment.people_signin[0].policy_arn == "arn:aws:iam::aws:policy/SignInLocalDevelopmentAccess"
    error_message = "팀원 CLI 는 aws login"
  }
  assert {
    condition     = !strcontains(aws_iam_group_policy.people[0].policy, "CreateAccessKey")
    error_message = "팀원은 액세스 키를 만들지 않는다"
  }
  assert {
    condition     = length(aws_iam_user_login_profile.people) == 0
    error_message = "공개키가 없으면 콘솔 로그인을 만들지 않는다"
  }
}
run "people_console_login" {
  command = plan
  variables {
    people              = ["sdy", "psh"]
    people_pgp_key_file = "people.pgp.b64"
  }
  assert {
    condition     = length(aws_iam_user_login_profile.people) == 2 && alltrue([for p in aws_iam_user_login_profile.people : p.password_reset_required])
    error_message = "팀원 콘솔 로그인 — 첫 로그인에서 비밀번호를 바꾼다"
  }
}
run "release_signers_ecr_push_only" {
  command = plan
  variables {
    people          = ["sdy", "psh"]
    release_signers = ["sdy"]
  }
  assert {
    condition     = length(aws_iam_group.release_signers) == 1 && aws_iam_group_membership.release_signers[0].users == toset(["sdy"])
    error_message = "서명 담당 그룹에 적은 사람만"
  }
  assert {
    condition     = strcontains(aws_iam_group_policy.release_signers[0].policy, "repository/compweb") && strcontains(aws_iam_group_policy.release_signers[0].policy, "ecr:PutImage")
    error_message = "compweb 저장소에 올리기"
  }
  assert {
    condition     = !strcontains(aws_iam_group_policy.release_signers[0].policy, "ecr:BatchDeleteImage") && !strcontains(aws_iam_group_policy.release_signers[0].policy, "SetRepositoryPolicy") && !strcontains(aws_iam_group_policy.release_signers[0].policy, "\"*\",\"Action\":[\"ecr:*")
    error_message = "지우기 · 정책 바꾸기 없음"
  }
}
run "release_signers_must_be_people" {
  command = plan
  variables {
    people          = ["sdy"]
    release_signers = ["psh"]
  }
  expect_failures = [aws_iam_group.release_signers]
}
run "release_signers_default_none" {
  command = plan
  variables { people = ["sdy"] }
  assert {
    condition     = length(aws_iam_group.release_signers) == 0
    error_message = "기본은 만들지 않는다"
  }
}
