# DR 전용 계정 — 늘 있는 것. 사람이 관리자로 적용한다(3차 B-4 · B-9 · D-7 · C-6 · C-8 · D-9)
# 복구 사이트(site)가 쓸 IAM 역할도 여기서 만든다 — GitHub 역할에는 IAM 쓰기가 없다(D-3)

data "aws_caller_identity" "me" {}
data "aws_region" "here" {}

locals {
  me           = data.aws_caller_identity.me.account_id
  region       = data.aws_region.here.region
  trail_bucket = "nube-it-kr-dr-trail" # 백업 · 감사 계정(backup 루트가 이 계정의 CloudTrail · 흐름 로그 쓰기를 허용)
}

# ── KMS 키(B-9) — DRS 복제 디스크용. 삭제 예약 · 비활성은 키 관리 역할만
# 맡을 수 있는 사람은 정해 둔 IAM 사용자(MFA)뿐 — 계정 루트에 열면 계정 관리자도 이 역할을 맡을 수 있다
resource "aws_iam_role" "kms_admin" {
  name = "kms-key-admin"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = [for u in var.kms_admin_users : "arn:aws:iam::${local.me}:user/${u}"] }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
}

# 키 정책은 계정에 위임만 한다 — 이 역할이 키를 관리하려면 IAM 권한이 따로 있어야 한다. 사용(Encrypt · Decrypt)은 주지 않는다
resource "aws_iam_role_policy" "kms_admin" {
  role = aws_iam_role.kms_admin.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Resource = aws_kms_key.drs.arn, Action = [
        "kms:DescribeKey", "kms:EnableKey", "kms:DisableKey", "kms:ScheduleKeyDeletion",
        "kms:CancelKeyDeletion", "kms:PutKeyPolicy", "kms:TagResource",
        "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags", "kms:ListKeyPolicies",
      ] },
      # 콘솔 키 목록 화면 — 목록 조회는 리소스 단위로 제한할 수 없다(키 내용 · 사용 권한 아님)
      { Effect = "Allow", Resource = "*", Action = ["kms:ListKeys", "kms:ListAliases"] },
    ]
  })
}

data "aws_iam_policy_document" "kms" {
  statement {
    sid       = "AccountAdminExceptDestroy"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.me}:root"]
    }
  }
  statement {
    sid       = "OnlyKeyAdminMayDestroy"
    effect    = "Deny"
    actions   = ["kms:ScheduleKeyDeletion", "kms:DisableKey"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [aws_iam_role.kms_admin.arn]
    }
  }
  statement {
    sid       = "DrsViaEc2"
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey", "kms:CreateGrant"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.me}:role/aws-service-role/drs.amazonaws.com/AWSServiceRoleForElasticDisasterRecovery"]
    }
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ec2.${local.region}.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "drs" {
  description             = "DRS 복제 디스크(3차 B-9)"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json
  lifecycle { prevent_destroy = true }
}

resource "aws_kms_alias" "drs" {
  name          = "alias/drs-replication"
  target_key_id = aws_kms_key.drs.key_id
}

# ── DRS 복제 자리(D-7) — 복구 사이트가 없을 때(콜드)도 복제는 계속되므로 작은 상시 VPC 에 둔다
module "staging_vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.7.3"

  name                    = "dr-staging"
  cidr                    = "10.79.0.0/24"
  azs                     = ["${local.region}a"]
  public_subnets          = ["10.79.0.0/25"]
  map_public_ip_on_launch = true
  enable_nat_gateway      = false

  # 흐름 로그(C-8) — 백업 · 감사 계정 감사 버킷의 flow/ 아래로
  enable_flow_log           = true
  flow_log_destination_type = "s3"
  flow_log_destination_arn  = "arn:aws:s3:::${local.trail_bucket}/flow/"
}

resource "aws_security_group" "replication" {
  name        = "drs-replication"
  description = "DRS replication servers - TCP 1500 from on-prem egress only"
  vpc_id      = module.staging_vpc.vpc_id

  ingress {
    description = "DRS replication (on-prem egress public IP)"
    from_port   = 1500
    to_port     = 1500
    protocol    = "tcp"
    cidr_blocks = var.onprem_egress_cidrs
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_drs_replication_configuration_template" "this" {
  associate_default_security_group        = false
  bandwidth_throttling                    = 0
  create_public_ip                        = true
  data_plane_routing                      = "PUBLIC_IP"
  default_large_staging_disk_type         = "GP3"
  ebs_encryption                          = "CUSTOM"
  ebs_encryption_key_arn                  = aws_kms_key.drs.arn
  replication_server_instance_type        = "t3.small"
  replication_servers_security_groups_ids = [aws_security_group.replication.id]
  staging_area_subnet_id                  = module.staging_vpc.public_subnets[0]
  use_dedicated_replication_server        = false
  staging_area_tags                       = { Project = "cld3-dr" }

  # 시점 스냅숏(3.2) — 10분마다 1시간, 매시 24시간, 매일 7일
  pit_policy {
    enabled            = true
    interval           = 10
    retention_duration = 60
    units              = "MINUTE"
    rule_id            = 1
  }
  pit_policy {
    enabled            = true
    interval           = 1
    retention_duration = 24
    units              = "HOUR"
    rule_id            = 2
  }
  pit_policy {
    enabled            = true
    interval           = 1
    retention_duration = 7
    units              = "DAY"
    rule_id            = 3
  }
}

# ── ECR(B-7) — 자체 이미지만. 판 태그 덮어쓰기 금지 — cosign 서명 태그(sha256-*)만 예외(B-8: 릴리스 서명을 CI 서명 옆에 더한다)
resource "aws_ecr_repository" "compweb" {
  name                 = "compweb"
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"
  image_tag_mutability_exclusion_filter {
    filter      = "sha256-*"
    filter_type = "WILDCARD"
  }
  image_scanning_configuration { scan_on_push = true }
}

resource "aws_ecr_lifecycle_policy" "compweb" {
  repository = aws_ecr_repository.compweb.name
  policy = jsonencode({ rules = [{
    rulePriority = 1, description = "keep last 20"
    selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 20 }
    action       = { type = "expire" }
  }] })
}

# ── 공개 영역(D-5 · D-9) — 도메인 등록처의 NS 를 이 영역의 NS 네 개로 위임한다(출력 name_servers)
resource "aws_route53_zone" "public" {
  name = "nube.it.kr"
  lifecycle { prevent_destroy = true }
}

# GitHub apply 역할(bootstrap-dr)이 공개 영역만은 지우지 못하게 — 사설 영역(nube.it.kr)은 site 가 그날 지운다
# 역할은 bootstrap-dr 것이지만 영역 ARN 은 여기서 생기므로 여기서 붙인다
resource "aws_iam_role_policy" "gh_apply_protect_public_zone" {
  name = "protect-public-zone"
  role = "gh-dr-apply"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "NeverDeletePublicZone"
      Effect   = "Deny"
      Action   = "route53:DeleteHostedZone"
      Resource = aws_route53_zone.public.arn
    }]
  })
}

# ── Roles Anywhere(B-4) — 온프레미스 CA 를 믿고, 인증서 CN 으로 머신을 가린다
resource "aws_rolesanywhere_trust_anchor" "ca" {
  name    = "netseg-internal-ca"
  enabled = true
  source {
    source_type = "CERTIFICATE_BUNDLE"
    source_data { x509_certificate_data = replace(file(var.ca_cert_file), "\r\n", "\n") } # Windows CRLF → AWS 저장 형식(LF)
  }
}

locals {
  ra_roles = {
    drs-agent-install = { cn = ["db-b"], managed = ["arn:aws:iam::aws:policy/AWSElasticDisasterRecoveryAgentInstallationPolicy"] }
    ecr-push          = { cn = ["sec-1-runner"], managed = [] }
    acme-dns          = { cn = ["edge-a", "edge-b"], managed = [] }
    grafana-read      = { cn = ["ops-1"], managed = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"] }
  }
}

resource "aws_iam_role" "ra" {
  for_each = local.ra_roles
  name     = each.key
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"]
      Principal = { Service = "rolesanywhere.amazonaws.com" }
      Condition = {
        ArnEquals    = { "aws:SourceArn" = aws_rolesanywhere_trust_anchor.ca.arn }
        StringEquals = { "aws:PrincipalTag/x509Subject/CN" = each.value.cn }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ra" {
  for_each   = { for p in flatten([for r, v in local.ra_roles : [for m in v.managed : { r = r, m = m }]]) : "${p.r}|${p.m}" => p }
  role       = aws_iam_role.ra[each.value.r].name
  policy_arn = each.value.m
}

resource "aws_iam_role_policy" "ecr_push" {
  role = aws_iam_role.ra["ecr-push"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
      { Effect = "Allow", Resource = aws_ecr_repository.compweb.arn, Action = [
        "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
      ] },
    ]
  })
}

# lego(DNS-01) — _acme-challenge TXT 만 바꿀 수 있다. 새어도 전환 레코드는 못 바꾼다(D-5)
resource "aws_iam_role_policy" "acme_dns" {
  role = aws_iam_role.ra["acme-dns"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["route53:ListHostedZonesByName", "route53:ListHostedZones", "route53:GetChange"], Resource = "*" },
      { Effect = "Allow", Action = "route53:ListResourceRecordSets", Resource = aws_route53_zone.public.arn },
      { Effect = "Allow", Action = "route53:ChangeResourceRecordSets", Resource = aws_route53_zone.public.arn,
        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["_acme-challenge.nube.it.kr"]
            "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
          }
      } },
    ]
  })
}

resource "aws_rolesanywhere_profile" "servers" {
  name             = "onprem-servers"
  enabled          = true
  duration_seconds = 3600
  role_arns        = [for r in aws_iam_role.ra : r.arn]
}

# ── 복구 사이트가 쓸 역할(site 가 넘겨받아 쓴다)
resource "aws_iam_role" "eks_cluster" {
  name = "dr-eks-cluster"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = ["sts:AssumeRole", "sts:TagSession"], Principal = { Service = "eks.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_cluster" {
  for_each   = toset(["AmazonEKSClusterPolicy", "AmazonEKSComputePolicy", "AmazonEKSBlockStoragePolicy", "AmazonEKSLoadBalancingPolicy", "AmazonEKSNetworkingPolicy"])
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}

resource "aws_iam_role" "eks_node" {
  name = "dr-eks-auto-node"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_node" {
  for_each   = toset(["AmazonEKSWorkerNodeMinimalPolicy", "AmazonEC2ContainerRegistryPullOnly"])
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}

# Kyverno(복구 클러스터)가 ECR 에서 서명을 읽는다 — EKS Pod Identity(site-apps 가 연결)
resource "aws_iam_role" "kyverno_ecr" {
  name = "dr-kyverno-ecr-read"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = ["sts:AssumeRole", "sts:TagSession"], Principal = { Service = "pods.eks.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy_attachment" "kyverno_ecr" {
  role       = aws_iam_role.kyverno_ecr.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# 복구 DB 서버(DRS 로 뜬 db-b) — SSM 접속 + 사설 영역의 DB 이름 두 개만 바꿀 수 있다(A-10)
resource "aws_iam_role" "recovered_db" {
  name = "dr-recovered-db"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy_attachment" "recovered_db_ssm" {
  role       = aws_iam_role.recovered_db.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "recovered_db_dns" {
  role = aws_iam_role.recovered_db.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["route53:ListHostedZonesByName", "route53:GetChange"], Resource = "*" },
      { Effect = "Allow", Action = "route53:ChangeResourceRecordSets", Resource = "arn:aws:route53:::hostedzone/*",
        Condition = { "ForAllValues:StringEquals" = {
          "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["db-pg.nube.it.kr", "db-maria.nube.it.kr"]
      } } },
    ]
  })
}

resource "aws_iam_instance_profile" "recovered_db" {
  name = "dr-recovered-db"
  role = aws_iam_role.recovered_db.name
}

# ── 감시(C-8) — GuardDuty 기본 탐지, 기록은 백업 · 감사 계정으로, 위험한 조작은 메일로
resource "aws_guardduty_detector" "this" {
  enable = true
}

# 기본 탐지(CloudTrail 관리 이벤트 · VPC 흐름 · DNS)만 쓴다. 새 탐지기는 추가 보호 기능을 모두 켜므로 끄는 것을 코드에 둔다
# (2026-10-27 조회 때 S3 데이터 이벤트 · EKS 감사 · EBS 악성코드 · RDS · Lambda 가 켜져 있었다). 재해 기간의 EKS 감사 로그는
# GuardDuty 가 아니라 클러스터 제어부 로그로 남긴다(site 의 EKS 모듈 기본 enabled_log_types = audit · api · authenticator)
locals {
  # 끄는 기능의 하위 기능(2026-10-27 get-detector 기준)
  guardduty_sub = {
    RDS_LOGIN_EVENTS   = ["RDS_DATA_RISK"]
    RUNTIME_MONITORING = ["EKS_ADDON_MANAGEMENT", "ECS_FARGATE_AGENT_MANAGEMENT", "EC2_AGENT_MANAGEMENT"]
  }
}

resource "aws_guardduty_detector_feature" "this" {
  for_each = toset(["S3_DATA_EVENTS", "EKS_AUDIT_LOGS", "EBS_MALWARE_PROTECTION", "RDS_LOGIN_EVENTS", "LAMBDA_NETWORK_LOGS", "RUNTIME_MONITORING"])

  detector_id = aws_guardduty_detector.this.id
  name        = each.value
  status      = "DISABLED"

  # 하위 기능도 적는다 — 적지 않으면 AWS 가 돌려주는 하위 설정(모두 DISABLED)을 지우려는 변경이 plan 마다 나온다
  dynamic "additional_configuration" {
    for_each = lookup(local.guardduty_sub, each.key, [])
    content {
      name   = additional_configuration.value
      status = "DISABLED"
    }
  }
}

resource "aws_cloudtrail" "dr" {
  name                          = "dr-account"
  s3_bucket_name                = local.trail_bucket
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
}

resource "aws_sns_topic" "alerts" {
  name = "dr-alerts"
}

resource "aws_sns_topic_subscription" "mail" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sns:Publish", Resource = aws_sns_topic.alerts.arn, Principal = { Service = "events.amazonaws.com" } }]
  })
}

locals {
  alert_rules = {
    drs-replication-stalled = { source = ["aws.drs"], detail-type = ["DRS Source Server Data Replication Stalled Change"] }
    kms-destroy = { source = ["aws.kms"], detail-type = ["AWS API Call via CloudTrail"],
    detail = { eventName = ["ScheduleKeyDeletion", "DisableKey", "PutKeyPolicy"] } }
    drs-stop = { source = ["aws.drs"], detail-type = ["AWS API Call via CloudTrail"],
    detail = { eventName = ["StopReplication", "DisconnectSourceServer", "DeleteSourceServer", "UpdateReplicationConfiguration"] } }
    guardduty-high = { source = ["aws.guardduty"], detail-type = ["GuardDuty Finding"],
    detail = { severity = [{ numeric = [">=", 7] }] } }
  }
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each      = local.alert_rules
  name          = each.key
  event_pattern = jsonencode(each.value)
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.alert_rules
  rule     = aws_cloudwatch_event_rule.alert[each.key].name
  arn      = aws_sns_topic.alerts.arn
}
