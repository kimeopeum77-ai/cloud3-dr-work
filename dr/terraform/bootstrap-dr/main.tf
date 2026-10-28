# DR 전용 계정 기반 — 사람이 관리자로 한 번 적용한다(3차 B-2 · D-3 · C-7). 지우지 않는다
# 처음 한 번은 로컬 state 로 적용하고 S3 로 옮겼다(README, 2026-10-21) — 지금은 backend.tf(S3)

data "aws_caller_identity" "me" {}

# ── Terraform state 버킷 — 다섯 루트가 함께 쓴다(키만 다름), S3 기본 잠금(use_lockfile)
resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── GitHub Actions — 장기 키 없이 OIDC 로 역할을 맡는다
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  # OIDC sub 의 저장소 부분 — 변경 불가 형식(variables.tf 의 github_org_id 설명)
  repo        = "${var.github_org}@${var.github_org_id}/${var.tf_repo}@${var.tf_repo_id}"
  image_repo  = "${var.github_org}@${var.github_org_id}/${var.image_repo}@${var.image_repo_id}"
  role_prefix = "dr"
}

data "aws_iam_policy_document" "gh_trust" {
  for_each = {
    # plan 은 읽기 전용(ReadOnlyAccess) — PR 의 plan 과, main 에서 사람이 적용할 plan 파일을 만드는 dr-plan 워크플로가 맡는다
    plan  = ["repo:${local.repo}:pull_request", "repo:${local.repo}:ref:refs/heads/main"]
    apply = ["repo:${local.repo}:ref:refs/heads/main"] # main 에 합쳐진 것만 apply — 무료 비공개 저장소라 보호 규칙이 없다. APPLY_ROLE_ARN 은 훈련 때만 넣는다
  }
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = each.value
    }
  }
}

resource "aws_iam_role" "gh_plan" {
  name               = "gh-dr-plan"
  assume_role_policy = data.aws_iam_policy_document.gh_trust["plan"].json
}

resource "aws_iam_role_policy_attachment" "gh_plan_read" {
  role       = aws_iam_role.gh_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role" "gh_apply" {
  name               = "gh-dr-apply"
  assume_role_policy = data.aws_iam_policy_document.gh_trust["apply"].json
}

# 복구 사이트(site · site-apps)만 만들고 지운다. IAM 쓰기 · KMS 키 삭제 · DRS 설정 변경은 없다(D-3)
data "aws_iam_policy_document" "gh_apply" {
  statement {
    sid = "SiteResources"
    actions = [
      "ec2:*", "elasticloadbalancing:*", "eks:*", "acm:*", "wafv2:*", "logs:*",
      "route53:*", "autoscaling:Describe*", "ssm:GetParameter*", "sts:GetCallerIdentity",
      "iam:Get*", "iam:List*", "kms:DescribeKey", "kms:ListAliases",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "PassOnlyPreparedRoles"
    actions   = ["iam:PassRole"]
    resources = [for n in ["dr-eks-cluster", "dr-eks-auto-node", "dr-recovered-db", "dr-kyverno-ecr-read"] : "arn:aws:iam::${data.aws_caller_identity.me.account_id}:role/${n}"]
  }
  statement {
    sid       = "ServiceLinkedRoles"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["*"]
    condition {
      test     = "StringLike"
      variable = "iam:AWSServiceName"
      values   = ["eks.amazonaws.com", "elasticloadbalancing.amazonaws.com", "autoscaling.amazonaws.com"]
    }
  }
  statement {
    sid       = "State"
    actions   = ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/site/*", "${aws_s3_bucket.state.arn}/site-apps/*"]
  }
  # 영역 지우기는 막지 않는다 — site 가 사설 영역(nube.it.kr)을 그날 지운다. 공개 영역만 dr-base 가 막는다(protect-public-zone)
  statement {
    sid       = "NeverFromCI"
    effect    = "Deny"
    actions   = ["ec2:DeleteSnapshot", "ec2:DeregisterImage"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "gh_apply" {
  role   = aws_iam_role.gh_apply.id
  policy = data.aws_iam_policy_document.gh_apply.json
}
# 골든 이미지 빌드 전용(C-7) — 관리 평면 역할과 나눈다. 임시 EC2 · AMI 등록만
data "aws_iam_policy_document" "gh_image_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.image_repo}:ref:refs/heads/main"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "gh_image" {
  name               = "gh-image-build"
  assume_role_policy = data.aws_iam_policy_document.gh_image_trust.json
}

# 지우는 권한은 태그로 좁힌다 — 이 역할로 DRS 복구 시점 스냅샷 · 복구 인스턴스 · 다른 이미지를 지우지 못하게
#   golden-db-build: Packer 가 굽는 동안 만드는 임시 인스턴스 · 키페어 · 보안 그룹(dr/packer 의 run_tags)
#   golden-db:       구운 이미지와 그 스냅샷(tags · snapshot_tags) — dr-image 의 "최근 3개만" 이 지운다
data "aws_iam_policy_document" "gh_image" {
  statement {
    sid = "Build"
    actions = [
      "ec2:RunInstances", "ec2:Describe*", "ec2:CreateImage", "ec2:RegisterImage", "ec2:CreateTags",
      "ec2:CreateSnapshot", "ec2:CreateKeyPair", "ec2:CreateSecurityGroup", "ec2:AuthorizeSecurityGroupIngress",
      "ssm:GetParameter",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "CleanUpBuildOnly"
    actions   = ["ec2:StopInstances", "ec2:TerminateInstances", "ec2:DeleteKeyPair", "ec2:DeleteSecurityGroup"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Role"
      values   = ["golden-db-build"]
    }
  }
  statement {
    sid       = "RetireOldGoldenImages"
    actions   = ["ec2:DeregisterImage", "ec2:DeleteSnapshot"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Role"
      values   = ["golden-db"]
    }
  }
  # 태그를 바꿔 붙여 위 조건을 넘는 것은 막지 못한다(CreateTags 는 굽는 데 필요) — DRS 가 만든 것만은 따로 거부한다
  statement {
    sid    = "NeverTouchDrs"
    effect = "Deny"
    actions = [
      "ec2:StopInstances", "ec2:TerminateInstances", "ec2:DeregisterImage", "ec2:DeleteSnapshot",
      "ec2:CreateTags", "ec2:DeleteTags",
    ]
    resources = ["*"]
    condition {
      test     = "Null"
      variable = "aws:ResourceTag/AWSElasticDisasterRecoveryManaged"
      values   = ["false"]
    }
  }
}

resource "aws_iam_role_policy" "gh_image" {
  role   = aws_iam_role.gh_image.id
  policy = data.aws_iam_policy_document.gh_image.json
}

# ── 예산 경보(B-2) — 실제 비용 기준 $50 · $100 · $150
resource "aws_budgets_budget" "monthly" {
  name         = "dr-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.budget_limit_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = [50, 100, 150]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "ABSOLUTE_VALUE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}

# ── 사람 접속(4.2) — 관리자는 계정 소유자뿐이다(소유자 IAM 사용자는 Terraform 밖). people 은 팀원 —
# 사람마다 IAM 사용자 + MFA. 역할 전환 없이 로그인하면 바로 읽기(그룹에 ReadOnlyAccess, 2026-10-22 결정)
# MFA 로 로그인하지 않으면 비밀번호 바꾸기 · MFA 달기 말고는 모두 거부한다(DenyAllWithoutMFA). 기본값 people = [] 이면 만들지 않는다
# 콘솔 로그인 — 임시 비밀번호를 Terraform 이 만들고, 첫 로그인에서 반드시 바꾼다(password_reset_required)
# 비밀번호는 PGP 공개키(people_pgp_key_file)로 암호화해 state · 출력에 남긴다 — 팀원(읽기 전용)은 state 를 읽을 수 있어
# 평문이면 서로의 임시 비밀번호가 보인다. 푸는 법: README 의 "팀원 임시 비밀번호"
resource "aws_iam_user" "people" {
  for_each      = toset(var.people)
  name          = each.value
  force_destroy = true
}

resource "aws_iam_user_login_profile" "people" {
  for_each                = var.people_pgp_key_file == null ? {} : aws_iam_user.people
  user                    = each.value.name
  pgp_key                 = trimspace(file("${path.module}/${var.people_pgp_key_file}"))
  password_length         = 20
  password_reset_required = true
  # 각자 비밀번호를 바꾼 뒤에도 다시 만들지 않는다(키를 바꿔도 마찬가지 — 다시 주려면 taint)
  lifecycle { ignore_changes = [password_length, password_reset_required, pgp_key] }
}

resource "aws_iam_group" "people" {
  count = length(var.people) > 0 ? 1 : 0
  name  = "${local.role_prefix}-people"
}

resource "aws_iam_group_membership" "people" {
  count = length(var.people) > 0 ? 1 : 0
  name  = "${local.role_prefix}-people"
  group = aws_iam_group.people[0].name
  users = [for u in aws_iam_user.people : u.name]
}

resource "aws_iam_group_policy" "people" {
  count = length(var.people) > 0 ? 1 : 0
  group = aws_iam_group.people[0].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # 자기 비밀번호 · MFA 만. 액세스 키는 만들지 않는다 — CLI 는 aws login(브라우저 로그인)
      { Effect = "Allow", Resource = "arn:aws:iam::*:user/$${aws:username}", Action = [
        "iam:ChangePassword", "iam:GetUser", "iam:GetLoginProfile",
        "iam:EnableMFADevice", "iam:ListMFADevices", "iam:ResyncMFADevice",
      ] },
      { Effect = "Allow", Resource = "arn:aws:iam::*:mfa/*", Action = ["iam:CreateVirtualMFADevice"] },
      { Effect = "Allow", Resource = "*", Action = ["iam:GetAccountPasswordPolicy", "iam:ListVirtualMFADevices"] }, # 콘솔 MFA 화면
      # MFA 없이 로그인했으면 첫 로그인 일(비밀번호 · MFA 달기)만 — 읽기(ReadOnlyAccess)도 막는다
      { Sid = "DenyAllWithoutMFA", Effect = "Deny", Resource = "*", NotAction = [
        "iam:ChangePassword", "iam:GetUser", "iam:GetLoginProfile", "iam:GetAccountPasswordPolicy",
        "iam:CreateVirtualMFADevice", "iam:EnableMFADevice", "iam:ListMFADevices", "iam:ListVirtualMFADevices",
        "iam:ResyncMFADevice", "sts:GetSessionToken",
        # aws login(CLI 브라우저 로그인)의 토큰 발급 — 토큰 요청에는 MFA 표시가 없을 수 있다. MFA 없이 받은 CLI 자격은 이 Deny 에 막혀 아무것도 못 한다
        "signin:AuthorizeOAuth2Access", "signin:CreateOAuth2Token",
        ], Condition = { BoolIfExists = { "aws:MultiFactorAuthPresent" = "false" } }
      },
    ]
  })
}

# aws login(CLI 브라우저 로그인) — ReadOnlyAccess 에 signin:* 이 없어 팀원 CLI 로그인이 막혔다(2026-10-28)
resource "aws_iam_group_policy_attachment" "people_signin" {
  count      = length(var.people) > 0 ? 1 : 0
  group      = aws_iam_group.people[0].name
  policy_arn = "arn:aws:iam::aws:policy/SignInLocalDevelopmentAccess"
}

resource "aws_iam_group_policy_attachment" "people_read" {
  count      = length(var.people) > 0 ? 1 : 0
  group      = aws_iam_group.people[0].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}



# ── 릴리스 서명 담당(3차 B-8) — 관리자 PC 에서 cosign 으로 ECR compweb 에 서명을 올린다(cosign copy --only=sig)
# 팀원은 읽기 전용이라 release_signers 에 적은 사람만 이 그룹에 더한다. 저장소 하나(compweb)에 받기 · 올리기만 —
# 지우기 · 수명 주기 · 저장소 정책 바꾸기는 없고, 태그는 덮어쓸 수 없다(IMMUTABLE, dr-base). MFA 없는 로그인은 people 그룹의 DenyAllWithoutMFA 가 막는다
resource "aws_iam_group" "release_signers" {
  count = length(var.release_signers) > 0 ? 1 : 0
  name  = "${local.role_prefix}-release-signers"
  lifecycle {
    precondition {
      condition     = alltrue([for u in var.release_signers : contains(var.people, u)])
      error_message = "release_signers 는 people 에 있는 팀원만(MFA · 읽기 전용 그룹에 먼저 있어야 한다)"
    }
  }
}

resource "aws_iam_group_membership" "release_signers" {
  count = length(var.release_signers) > 0 ? 1 : 0
  name  = "${local.role_prefix}-release-signers"
  group = aws_iam_group.release_signers[0].name
  users = [for u in var.release_signers : aws_iam_user.people[u].name]
}

resource "aws_iam_group_policy" "release_signers" {
  count = length(var.release_signers) > 0 ? 1 : 0
  group = aws_iam_group.release_signers[0].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # 로그인 토큰(aws ecr get-login-password) — 저장소를 고를 수 없는 동작
      { Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
      # cosign copy 는 원본 이미지를 확인(받기)하고 서명 층 · 매니페스트를 올린다
      { Effect = "Allow", Resource = "arn:aws:ecr:${var.region}:${data.aws_caller_identity.me.account_id}:repository/compweb", Action = [
        "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages", "ecr:ListImages",
        "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
      ] },
    ]
  })
}
