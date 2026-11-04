# 백업 · 감사 계정 — 사람이 관리자로 적용한다(3차 D-6 · B-4 · E-3 · C-8). 유료 플랜(2026-10-27 전환 — GuardDuty 를 쓰려고)
# 복구 사이트를 다루는 사람 · GitHub 역할은 이 계정에 권한이 없다(D3)

data "aws_caller_identity" "me" {}

locals {
  role_prefix  = "bk"
  human_roles  = { bk-admin = "arn:aws:iam::aws:policy/AdministratorAccess" }
  dump_bucket  = "nube-it-kr-dr-dump"
  trail_bucket = "nube-it-kr-dr-trail"
  lh_bucket    = "nube-it-kr-longhorn"
  me           = data.aws_caller_identity.me.account_id
}

# ── 덤프 버킷 — Object Lock(기본 보관) · 버전 관리 · 암호화 · 공개 차단 · 수명 주기
resource "aws_s3_bucket" "dump" {
  bucket              = local.dump_bucket
  object_lock_enabled = true
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "dump" {
  bucket = aws_s3_bucket.dump.id
  versioning_configuration { status = "Enabled" }
}

# 기본 보관이 없으면 Object Lock 을 켜도 새 객체가 잠기지 않는다(검증 보고서 지적)
resource "aws_s3_bucket_object_lock_configuration" "dump" {
  bucket = aws_s3_bucket.dump.id
  rule {
    default_retention {
      mode = var.lock_mode # 시험 중 GOVERNANCE, 최종 시연 COMPLIANCE(3.3)
      days = var.lock_days
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "dump" {
  bucket = aws_s3_bucket.dump.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" } # 덤프는 이미 온프레미스에서 암호화(rclone crypt)
  }
}

resource "aws_s3_bucket_public_access_block" "dump" {
  bucket                  = aws_s3_bucket.dump.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "dump" {
  bucket = aws_s3_bucket.dump.id
  rule {
    id     = "dump-35d" # E-3 — Object Lock 은 객체만 지킨다. 규칙은 바꾸거나 지울 수 있어 변경 시도 경보(C-8)가 본다
    status = "Enabled"
    filter { prefix = "db/" }
    expiration { days = 35 }
    noncurrent_version_expiration { noncurrent_days = 1 }
  }
  rule {
    id     = "sec-35d" # 온프레미스 재구축 — Gitea 데이터 폴더 전체(저장소 · 내장 DB · 패키지) · Wazuh 설정 백업(age 암호문). 날마다 한 벌, 35일
    status = "Enabled"
    filter { prefix = "sec/" }
    expiration { days = 35 }
    noncurrent_version_expiration { noncurrent_days = 1 }
  }
  rule {
    # 온프레미스 재구축 VM 이미지(복구 사이트 17장) — 첫 부팅 장치를 넣은 준비 이미지 zip. 지금 판은 지우지 않고(재해 때 받아야 한다),
    # 새로 올려 덮인 지난 판만 보관 기간이 끝난 뒤 지운다. 올리기는 bk-admin(사람)만, 쓰는 쪽은 저장소의 SHA-256 목록과 대조한다
    id     = "images-keep"
    status = "Enabled"
    filter { prefix = "images/" }
    noncurrent_version_expiration { noncurrent_days = var.lock_days + 1 }
  }
}

# ── Longhorn 백업 버킷(온프레미스 k3s 볼륨) — 덤프 버킷과 따로. Object Lock 없음
# Longhorn 은 객체를 올릴 때 체크섬 헤더(Content-MD5 · x-amz-checksum-*)를 보내지 않는다(backupstore 가 RequestChecksumCalculation
# WhenRequired 로 고정). 기본 보관이 걸린 덤프 버킷은 그 헤더를 요구해 모든 PutObject 가 InvalidRequest 였다(2026-10-30).
# 대신 버전 관리 + 지난 판 30일 보관: 쓰는 사용자(longhorn-backup)에게 판 지우기(DeleteObjectVersion) · 버킷 설정 권한이 없어,
# 키가 새도 지우기는 삭제 표시만 남기고 이전 판은 30일 남는다(거버넌스 모드 + 우회 권한 없음과 같은 효과). 설정 변경은 경보(tamper)가 본다
resource "aws_s3_bucket" "longhorn" {
  bucket = local.lh_bucket
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "longhorn" {
  bucket = aws_s3_bucket.longhorn.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "longhorn" {
  bucket = aws_s3_bucket.longhorn.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "longhorn" {
  bucket                  = aws_s3_bucket.longhorn.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "longhorn" {
  bucket = aws_s3_bucket.longhorn.id
  rule {
    id     = "noncurrent-30d" # Longhorn 이 보관 규칙(7개)대로 지운 블록 · 덮어쓴 메타데이터의 이전 판 — 30일 뒤 정리
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = var.lock_days }
    expiration { expired_object_delete_marker = true }
  }
  rule {
    id     = "abort-multipart-7d"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

# ── 감사 기록 — 두 계정의 CloudTrail 이 여기로
resource "aws_s3_bucket" "trail" {
  bucket = local.trail_bucket
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "trail" {
  bucket = aws_s3_bucket.trail.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_public_access_block" "trail" {
  bucket                  = aws_s3_bucket.trail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "trail" {
  bucket = aws_s3_bucket.trail.id
  rule {
    id     = "trail-180d"
    status = "Enabled"
    filter {}
    expiration { days = 180 }
  }
}

data "aws_iam_policy_document" "trail" {
  statement {
    sid       = "AclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.trail.arn]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com", "delivery.logs.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.me, var.dr_account_id]
    }
  }
  # DR 계정 VPC 흐름 로그(C-8) — flow/ 아래에만
  statement {
    sid       = "FlowLogWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.trail.arn}/flow/AWSLogs/${var.dr_account_id}/*"]
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.dr_account_id]
    }
  }
  statement {
    sid       = "Write"
    actions   = ["s3:PutObject"]
    resources = [for a in [local.me, var.dr_account_id] : "${aws_s3_bucket.trail.arn}/AWSLogs/${a}/*"]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.me, var.dr_account_id]
    }
  }

  # 기록은 지울 수 없다 — 누구든(관리자 포함). 180일 수명 주기는 S3 자신이 지우므로 이 거부에 걸리지 않는다.
  # Object Lock 은 기존 버킷에 켜면 되돌릴 수 없고 로그 전달과의 호환을 확인하지 못해 정책으로 막는다. 정책을 바꾸는 시도는 경보(tamper)가 본다
  statement {
    sid       = "NoDelete"
    effect    = "Deny"
    actions   = ["s3:DeleteObject", "s3:DeleteObjectVersion"]
    resources = ["${aws_s3_bucket.trail.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_s3_bucket_policy" "trail" {
  bucket = aws_s3_bucket.trail.id
  policy = data.aws_iam_policy_document.trail.json
}

resource "aws_cloudtrail" "backup" {
  name                          = "backup-account"
  s3_bucket_name                = aws_s3_bucket.trail.id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  depends_on                    = [aws_s3_bucket_policy.trail]
}

# ── Roles Anywhere — 온프레미스 CA(B-3)를 믿고, 인증서 CN 으로 머신을 가린다
resource "aws_rolesanywhere_trust_anchor" "ca" {
  name    = "netseg-internal-ca"
  enabled = true
  source {
    source_type = "CERTIFICATE_BUNDLE"
    source_data { x509_certificate_data = replace(file(var.ca_cert_file), "\r\n", "\n") } # Windows CRLF → AWS 저장 형식(LF)
  }
}

data "aws_iam_policy_document" "ra_trust" {
  for_each = { dump_put = ["db-b"], restore_read = ["db-a", "db-b", "restore-admin"], sec_backup = ["sec-1-backup"] }
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"]
    principals {
      type        = "Service"
      identifiers = ["rolesanywhere.amazonaws.com"]
    }
    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_rolesanywhere_trust_anchor.ca.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/x509Subject/CN"
      values   = each.value
    }
  }
}

# 덤프 넣기(dump-put) — db/ 아래에 넣기 · 목록만. 지우기 · 덮어쓰기 금지 · 보관 설정 변경 없음
resource "aws_iam_role" "dump_put" {
  name               = "dump-put"
  assume_role_policy = data.aws_iam_policy_document.ra_trust["dump_put"].json
}

data "aws_iam_policy_document" "dump_put" {
  statement {
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.dump.arn}/db/*"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.dump.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["db/*", "db/"]
    }
  }
}

resource "aws_iam_role_policy" "dump_put" {
  role   = aws_iam_role.dump_put.id
  policy = data.aws_iam_policy_document.dump_put.json
}

# 되돌리기 읽기(restore-read) — 평소 없다. 켤 때는 5명 중 3명 승인 뒤 -var restore_read_enabled=true
#   sec/gitea/ 는 age 암호문이다 — 받아도 팀 키(5명 중 3명 분할 키) 없이는 풀 수 없다
#   images/ 는 온프레미스 재구축 VM 이미지(비밀 없음) — 재해 때 새 PC 로 받는다
#   CN=restore-admin 은 복구 전용 — 서버를 모두 잃어도 받도록. 평소 인증서를 두지 않고, 그때 USB CA 로 서명한다
resource "aws_iam_role" "restore_read" {
  count              = var.restore_read_enabled ? 1 : 0
  name               = "restore-read"
  assume_role_policy = data.aws_iam_policy_document.ra_trust["restore_read"].json
}

data "aws_iam_policy_document" "restore_read" {
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.dump.arn}/db/*", "${aws_s3_bucket.dump.arn}/sec/gitea/*", "${aws_s3_bucket.dump.arn}/images/*"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.dump.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["db/*", "db/", "sec/gitea/*", "sec/gitea/", "images/*", "images/"]
    }
  }
}

resource "aws_iam_role_policy" "restore_read" {
  count  = var.restore_read_enabled ? 1 : 0
  role   = aws_iam_role.restore_read[0].id
  policy = data.aws_iam_policy_document.restore_read.json
}

# 온프레미스 재구축용 백업(복구 사이트 17장) — 인증서 CN 으로 나눈다. 둘 다 덤프 버킷의 자기 접두만
# SEC 백업 넣기(sec-backup-put) — sec/ 아래 넣기 · 목록만(지우기 · 덮어쓰기 금지, dump-put 과 같은 방식)
resource "aws_iam_role" "sec_backup" {
  name               = "sec-backup-put"
  assume_role_policy = data.aws_iam_policy_document.ra_trust["sec_backup"].json
}

data "aws_iam_policy_document" "sec_backup" {
  statement {
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.dump.arn}/sec/*"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.dump.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["sec/*", "sec/"]
    }
  }
}

resource "aws_iam_role_policy" "sec_backup" {
  role   = aws_iam_role.sec_backup.id
  policy = data.aws_iam_policy_document.sec_backup.json
}

# Longhorn 백업 저장소(longhorn-backup) — Longhorn 은 증분 블록을 읽고 보관 규칙대로 지운다. 지워도 버전 관리가 이전 판을 30일 지킨다
# IAM 사용자(고정 키) — Longhorn 은 백업 Secret 의 정해진 키만 엔진에 넘기고 AWS_SESSION_TOKEN 은 넘기지 않는다(longhorn-manager types.go,
# 2026-10-30 확인 — Roles Anywhere 임시 자격이 InvalidAccessKeyId). 그래서 다른 서버와 달리 장기 키를 쓴다. 권한은 Longhorn 버킷의 객체 넣기 ·
# 읽기 · 지우기 · 목록뿐 — 판 지우기(DeleteObjectVersion) · 버킷 설정 권한이 없어, 키가 새도 이전 판은 수명 주기(30일)까지 남는다
# 액세스 키는 Terraform 이 만들지 않는다(비밀 키가 state 에 남는다 — #51 과 같은 원칙) — aws iam create-access-key 로 발급해
# 곧바로 SOPS 로 암호화한다(netseg/gitops longhorn-backup-secrets). 교체할 때 새 키를 넣고 옛 키를 지운다
resource "aws_iam_user" "longhorn_backup" {
  name = "longhorn-backup"
  tags = { Purpose = "longhorn-backupstore" }
}

data "aws_iam_policy_document" "longhorn_backup" {
  statement {
    actions   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.longhorn.arn}/*"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.longhorn.arn]
  }
}

resource "aws_iam_user_policy" "longhorn_backup" {
  user   = aws_iam_user.longhorn_backup.name
  policy = data.aws_iam_policy_document.longhorn_backup.json
}

resource "aws_rolesanywhere_profile" "servers" {
  name             = "onprem-servers"
  enabled          = true
  duration_seconds = 3600
  role_arns        = concat([aws_iam_role.dump_put.arn, aws_iam_role.sec_backup.arn], aws_iam_role.restore_read[*].arn)
}

# ── 경보(C-8) — 보관 · 정책 · 기록을 바꾸려는 시도는 메일로
resource "aws_sns_topic" "alerts" {
  name = "backup-alerts"
}

resource "aws_sns_topic_subscription" "mail" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

data "aws_iam_policy_document" "alerts" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }
  }
  statement {
    sid       = "BackupMissingAlarm" # 아래 '백업이 오지 않음' 경보
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.me]
    }
  }
}

resource "aws_sns_topic_policy" "alerts" {
  arn    = aws_sns_topic.alerts.arn
  policy = data.aws_iam_policy_document.alerts.json
}

resource "aws_cloudwatch_event_rule" "tamper" {
  name = "backup-tamper"
  event_pattern = jsonencode({
    detail-type = ["AWS API Call via CloudTrail"]
    source      = ["aws.s3", "aws.cloudtrail"]
    detail = {
      eventName = [
        "PutObjectLockConfiguration", "PutBucketPolicy", "DeleteBucketPolicy", "PutBucketVersioning",
        "PutBucketLifecycle", "PutBucketLifecycleConfiguration", "DeleteBucketLifecycle", "DeleteBucket", "StopLogging", "DeleteTrail", "UpdateTrail",
        "PutBucketPublicAccessBlock", "DeleteBucketPublicAccessBlock", "PutBucketEncryption", "DeleteBucketEncryption", "PutEventSelectors",
      ]
    }
  })
}

resource "aws_cloudwatch_event_target" "tamper" {
  rule = aws_cloudwatch_event_rule.tamper.name
  arn  = aws_sns_topic.alerts.arn
}

# ── 백업이 오지 않음 — 온프레미스는 덤프 · 반출이 실패해도 알리지 않는다. 받는 쪽에서 '정해진 시간 안에 새 객체가 없음'을 본다
# 원인(덤프 실패 · 올리기 실패 · 인증서 만료 · 프록시 · 서버 정지)을 가리지 않고 잡는다. 온프레미스에 통신을 더하지 않는다
# 객체 생성 이벤트(EventBridge, 무료)를 규칙이 세고, 경보가 그 수(AWS/Events MatchedEvents, 무료 기본 지표)를 본다.
# S3 요청 지표는 쓰지 않는다 — 필터마다 유료 지표가 생긴다. 이벤트가 하나도 없으면 지표가 비므로 빈 값을 '없음'으로 본다
resource "aws_s3_bucket_notification" "dump" {
  bucket      = aws_s3_bucket.dump.id
  eventbridge = true
}

locals {
  # 접두사 · 이름. 둘 다 하루 한 벌(db: 자정 덤프 db-dump-s3, sec/gitea: 03:00 gitea-backup)이라 26시간을 본다
  backup_watch = {
    db        = { prefix = "db/", what = "DB 자정 덤프(db-b)" }
    sec-gitea = { prefix = "sec/gitea/", what = "Gitea 백업(sec-1)" }
  }
}

resource "aws_cloudwatch_event_rule" "backup_arrived" {
  for_each    = local.backup_watch
  name        = "backup-arrived-${each.key}"
  description = "${each.value.what} — 덤프 버킷에 새 객체(경보가 수를 센다, 대상 없음)"
  event_pattern = jsonencode({
    source      = ["aws.s3"]
    detail-type = ["Object Created"]
    detail = {
      bucket = { name = [aws_s3_bucket.dump.bucket] }
      object = { key = [{ prefix = each.value.prefix }] }
    }
  })
}

resource "aws_cloudwatch_metric_alarm" "backup_missing" {
  for_each            = local.backup_watch
  alarm_name          = "backup-missing-${each.key}"
  alarm_description   = "${each.value.what}가 26시간 동안 s3://${aws_s3_bucket.dump.bucket}/${each.value.prefix} 에 오지 않았다"
  namespace           = "AWS/Events"
  metric_name         = "MatchedEvents"
  dimensions          = { RuleName = aws_cloudwatch_event_rule.backup_arrived[each.key].name }
  statistic           = "Sum"
  period              = 3600 # 1시간 × 26 — 기간이 1시간 이상이면 평가 범위는 7일까지 된다
  evaluation_periods  = 26
  datapoints_to_alarm = 26 # 26시간 내내 0 일 때만. 하루 한 벌이므로 정상이면 늘 한 번은 들어온다
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching" # 이벤트가 없으면 지표가 비어 있다 — 비어 있음이 곧 '오지 않음'
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn] # 다시 들어오면 회복 메일
}

# ── GuardDuty(C-8) — 평소 사람이 보지 않는 계정의 자격 증명 탈취 · 이상 API · 덤프 버킷 이상 접근을 찾는다
# 기본 탐지(CloudTrail 관리 이벤트 · VPC 흐름 · DNS)는 탐지기를 켜면 함께 켜진다. 이 계정의 핵심은 덤프 버킷이므로
# S3 데이터 이벤트를 더한다. 이 계정에 없는 자원(EKS · EC2 · RDS · Lambda)의 보호는 끈다 — 새 탐지기는 기본으로 모두 켜진다
resource "aws_guardduty_detector" "this" {
  enable = true
}

locals {
  # 끄는 기능의 하위 기능(2026-10-27 get-detector 기준)
  guardduty_sub = {
    RDS_LOGIN_EVENTS   = ["RDS_DATA_RISK"]
    RUNTIME_MONITORING = ["EKS_ADDON_MANAGEMENT", "ECS_FARGATE_AGENT_MANAGEMENT", "EC2_AGENT_MANAGEMENT"]
  }
}

resource "aws_guardduty_detector_feature" "this" {
  for_each = {
    S3_DATA_EVENTS         = "ENABLED"
    EKS_AUDIT_LOGS         = "DISABLED"
    EBS_MALWARE_PROTECTION = "DISABLED"
    RDS_LOGIN_EVENTS       = "DISABLED"
    LAMBDA_NETWORK_LOGS    = "DISABLED"
    RUNTIME_MONITORING     = "DISABLED"
  }
  detector_id = aws_guardduty_detector.this.id
  name        = each.key
  status      = each.value

  # 하위 기능도 적는다 — 적지 않으면 AWS 가 돌려주는 하위 설정(모두 DISABLED)을 지우려는 변경이 plan 마다 나온다
  dynamic "additional_configuration" {
    for_each = lookup(local.guardduty_sub, each.key, [])
    content {
      name   = additional_configuration.value
      status = "DISABLED"
    }
  }
}

# 심각도 7 이상(High · Critical)만 메일로 — 변조 경보와 같은 주제
resource "aws_cloudwatch_event_rule" "guardduty_high" {
  name = "backup-guardduty-high"
  event_pattern = jsonencode({
    source      = ["aws.guardduty"]
    detail-type = ["GuardDuty Finding"]
    detail      = { severity = [{ numeric = [">=", 7] }] }
  })
}

resource "aws_cloudwatch_event_target" "guardduty_high" {
  rule = aws_cloudwatch_event_rule.guardduty_high.name
  arn  = aws_sns_topic.alerts.arn
}

# ── 사람 접속(4.2) — 이 계정은 소유자가 IAM 사용자를 직접 관리한다(2026-10-21 결정). 기본값 people = [] 이면
# 사용자 · 그룹을 만들지 않고 bk-admin 역할만 둔다(계정 안의 MFA 로그인 주체가 맡는다). people 을 주면 사람마다 IAM 사용자 + MFA
# 콘솔 비밀번호는 Terraform 이 다루지 않는다 — 관리자가 `aws iam create-login-profile --user-name <이름> --password-reset-required`
# 로 임시 비밀번호를 주고, 각자 첫 로그인에서 바꾸고 MFA 장치를 단다
resource "aws_iam_user" "people" {
  for_each      = toset(var.people)
  name          = each.value
  force_destroy = true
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
      { Effect = "Allow", Action = "sts:AssumeRole", Resource = [for r in aws_iam_role.human : r.arn] },
      { Effect = "Allow", Resource = "arn:aws:iam::*:user/$${aws:username}", Action = [
        "iam:ChangePassword", "iam:GetUser", "iam:CreateAccessKey", "iam:ListAccessKeys", "iam:DeleteAccessKey",
        "iam:EnableMFADevice", "iam:ListMFADevices", "iam:ResyncMFADevice",
      ] },
      { Effect = "Allow", Resource = "arn:aws:iam::*:mfa/*", Action = ["iam:CreateVirtualMFADevice"] },
    ]
  })
}

resource "aws_iam_role" "human" {
  for_each = local.human_roles
  name     = each.key
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = "arn:aws:iam::${local.me}:root" }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
  max_session_duration = 14400
}

resource "aws_iam_role_policy_attachment" "human" {
  for_each   = local.human_roles
  role       = aws_iam_role.human[each.key].name
  policy_arn = each.value
}
