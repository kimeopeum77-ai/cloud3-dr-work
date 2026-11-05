# 복구 사이트 — 재해 · 훈련 때 GitHub Actions(gh-dr-apply)가 세우고 그날 destroy 한다
# 역할 · 공개 영역 · KMS 는 dr-base 에 있고 이름으로 찾는다. 이 루트는 IAM 을 만들지 않는다

data "aws_region" "here" {}
data "aws_caller_identity" "me" {} # 읽기 전용 팀원 ARN(eks_viewer_users) — 계정 번호를 코드에 쓰지 않는다

data "aws_iam_role" "eks_cluster" { name = "dr-eks-cluster" }
data "aws_iam_role" "eks_node" { name = "dr-eks-auto-node" }

data "aws_route53_zone" "public" {
  name         = "nube.it.kr"
  private_zone = false
}

locals {
  region   = data.aws_region.here.region
  azs      = ["${local.region}a", "${local.region}c"]
  flow_log = "arn:aws:s3:::nube-it-kr-dr-trail/flow/" # 흐름 로그 — 백업 · 감사 계정 감사 버킷(backup 루트가 쓰기 허용)
}

# ── 복구 VPC(3.12) — 공개(ALB · NAT) · 앱(EKS 노드) · 데이터(복구 DB 서버)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.7.3"

  name             = "dr-site"
  cidr             = "10.80.0.0/16"
  azs              = local.azs
  public_subnets   = ["10.80.0.0/24", "10.80.1.0/24"]
  private_subnets  = ["10.80.10.0/24", "10.80.11.0/24"]
  database_subnets = ["10.80.20.0/24", "10.80.21.0/24"]

  enable_nat_gateway                 = true
  single_nat_gateway                 = true # 콜드라 재해 · 훈련 때만 과금
  create_database_subnet_group       = false
  create_database_subnet_route_table = true
  create_database_nat_gateway_route  = true # 복구 DB 서버의 SSM · 패키지

  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }

  enable_flow_log           = true
  flow_log_destination_type = "s3"
  flow_log_destination_arn  = local.flow_log
}

module "endpoints" {
  source  = "terraform-aws-modules/vpc/aws//modules/vpc-endpoints"
  version = "6.7.3"

  vpc_id = module.vpc.vpc_id
  endpoints = {
    s3 = { service = "s3", service_type = "Gateway",
    route_table_ids = concat(module.vpc.private_route_table_ids, module.vpc.database_route_table_ids) }
  }
}

# ── 클린룸 VPC(침해 모드, 3.1) — 바깥 연결 없음. SSM 은 인터페이스 엔드포인트로
module "cleanroom" {
  count   = var.cleanroom_enabled ? 1 : 0
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.7.3"

  name            = "dr-cleanroom"
  cidr            = "10.81.0.0/16"
  azs             = [local.azs[0]]
  private_subnets = ["10.81.10.0/24"]
  create_igw      = false

  enable_flow_log           = true
  flow_log_destination_type = "s3"
  flow_log_destination_arn  = local.flow_log
}

resource "aws_security_group" "cleanroom_endpoints" {
  count  = var.cleanroom_enabled ? 1 : 0
  name   = "dr-cleanroom-endpoints"
  vpc_id = module.cleanroom[0].vpc_id
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.81.0.0/16"]
  }
}

module "cleanroom_endpoints" {
  count   = var.cleanroom_enabled ? 1 : 0
  source  = "terraform-aws-modules/vpc/aws//modules/vpc-endpoints"
  version = "6.7.3"

  vpc_id             = module.cleanroom[0].vpc_id
  security_group_ids = [aws_security_group.cleanroom_endpoints[0].id]
  endpoints = { for s in ["ssm", "ssmmessages", "ec2messages"] : s => {
    service = s, private_dns_enabled = true, subnet_ids = module.cleanroom[0].private_subnets
  } }
}

# ── EKS Auto Mode — 역할은 dr-base 것. API 는 관리 대역에만 열고 사람은 access entry 로
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.29.0"

  name               = "nube-dr"
  kubernetes_version = var.kubernetes_version
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = module.vpc.private_subnets

  create_iam_role = false
  iam_role_arn    = data.aws_iam_role.eks_cluster.arn
  compute_config = {
    enabled       = true
    node_pools    = ["general-purpose", "system"]
    node_role_arn = data.aws_iam_role.eks_node.arn
  }
  create_node_iam_role = false

  create_kms_key    = false
  encryption_config = null

  # IRSA(OIDC 공급자)는 IAM 쓰기라 gh-dr-apply 가 못 만든다 — Pod Identity 만 쓴다(Kyverno, site-apps)
  enable_irsa = false

  # 공개 접근은 관리 대역만. GitHub 호스트 러너는 실행할 때만 자기 /32 를 더하고 끝나면 뺀다(site.yml)
  endpoint_private_access      = true
  endpoint_public_access       = true
  endpoint_public_access_cidrs = distinct(concat(var.admin_cidrs, var.ci_runner_cidrs))

  enable_cluster_creator_admin_permissions = true # gh-dr-apply 가 site-apps 를 적용한다
  access_entries = merge(
    { for i, arn in distinct(var.eks_admin_principal_arns) : "admin-${i}" => { # 사람 kubectl — CI 는 EKS_ADMIN_ARNS
      principal_arn = arn
      policy_associations = { admin = {
        policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
        access_scope = { type = "cluster" }
      } }
    } },
    # 팀원 읽기 전용 — 콘솔 '리소스' 탭 · kubectl get. AmazonEKSViewPolicy 는 Secret 내용을 읽지 못한다. CI 는 EKS_VIEWER_USERS
    # 이 계정의 IAM 사용자(bootstrap-dr people — ReadOnlyAccess · MFA)라 IAM 쪽 eks:Describe* · List* 는 이미 있다
    { for u in distinct(var.eks_viewer_users) : "view-${u}" => {
      principal_arn = "arn:aws:iam::${data.aws_caller_identity.me.account_id}:user/${u}"
      policy_associations = { view = {
        policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
        access_scope = { type = "cluster" }
      } }
    } },
  )
}

# ── 복구 DB 서버 자리 — DRS 기동 설정(CLI)이 이 보안 그룹 · 데이터 서브넷을 쓴다
resource "aws_security_group" "db" {
  name        = "dr-db"
  description = "Recovered DB - 3306 and 5432 from app subnets only"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = module.vpc.private_subnets_cidr_blocks
  }
  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = module.vpc.private_subnets_cidr_blocks
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ── DB 이름 — 승격 플레이북이 db-pg · db-maria 를 복구 DB 서버 주소로 바꾼다
resource "aws_route53_zone" "private" {
  name = "nube.it.kr"
  vpc { vpc_id = module.vpc.vpc_id }
  # 승격 플레이북이 넣은 db-pg · db-maria 는 Terraform 이 모른다 — 남아 있으면 destroy 가 HostedZoneNotEmpty 로 멈췄다(2026-11-05 회수 R12)
  force_destroy = true
}

# 클러스터 안에서도 앱 이름이 풀리게 — 사설 영역이 있으면 VPC 안은 공개 영역을 보지 않아 keycloak.nube.it.kr 을 못 풀었다
# (점검 웹 OIDC discovery 실패, 2026-11-05 훈련). 별칭은 ALB 의 공인 주소로 풀리므로 파드는 NAT 를 거쳐 들어온다 — 아래 보안 그룹이 NAT 주소를 받는다
resource "aws_route53_record" "app_private" {
  for_each = var.apps
  zone_id  = aws_route53_zone.private.zone_id
  name     = "${each.value.host}.nube.it.kr"
  type     = "A"
  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = false
  }
}

# ── ALB — 이름별로 나누고, Keycloak 관리 콘솔은 관리 대역만. 대상 그룹은 TargetGroupBinding(site-apps)이 채운다
resource "aws_acm_certificate" "wild" {
  domain_name       = "*.nube.it.kr"
  validation_method = "DNS"
  lifecycle { create_before_destroy = true }
}

# 검증 레코드 — 키를 도메인 이름으로 고정한다(값은 적용 때 정해져도 plan 이 짜진다)
resource "aws_route53_record" "cert" {
  for_each = toset(["*.nube.it.kr"])
  zone_id  = data.aws_route53_zone.public.zone_id
  name     = one([for o in aws_acm_certificate.wild.domain_validation_options : o.resource_record_name if o.domain_name == each.key])
  type     = one([for o in aws_acm_certificate.wild.domain_validation_options : o.resource_record_type if o.domain_name == each.key])
  records  = [one([for o in aws_acm_certificate.wild.domain_validation_options : o.resource_record_value if o.domain_name == each.key])]
  ttl      = 60
}

resource "aws_acm_certificate_validation" "wild" {
  certificate_arn         = aws_acm_certificate.wild.arn
  validation_record_fqdns = [for r in aws_route53_record.cert : r.fqdn]
}

resource "aws_security_group" "alb" {
  name        = "dr-alb"
  description = "ALB - HTTPS from allowed ranges"
  vpc_id      = module.vpc.vpc_id
  # 들어오는 규칙은 아래 aws_vpc_security_group_ingress_rule 로만 — 인라인 ingress 와 섞으면 적용할 때마다 서로 지운다
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["10.80.0.0/16"]
  }
}

# ALB → 파드(TargetGroupBinding 은 파드 주소를 대상으로 넣는다) — 앱 포트 · 상태 확인 포트를 포트마다 한 번만.
# 서비스마다 만들면 keycloak · netbox 가 같은 8080 이라 같은 규칙이 두 번 생겨 AWS 가 InvalidPermission.Duplicate 로 거절했다(2026-11-04 훈련)
locals {
  alb_pod_ports = toset(distinct(concat(
    [for v in var.apps : tostring(v.port)],
    [for v in var.apps : tostring(v.health_port) if v.health_port != null],
  )))
}

resource "aws_vpc_security_group_ingress_rule" "alb_to_pods" {
  for_each                     = local.alb_pod_ports
  security_group_id            = module.eks.cluster_primary_security_group_id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
  ip_protocol                  = "tcp"
}

# 허용 대역 · 관리 대역 → ALB 443
resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  for_each          = toset(distinct(concat(var.allowed_cidrs, var.admin_cidrs)))
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = each.key
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# NAT 공인 주소 → ALB 443 — 클러스터 안 파드가 앱 이름(사설 영역 별칭 → ALB 공인 주소)으로 들어올 때(OIDC discovery 등).
# NAT 는 하나(single_nat_gateway) — 주소는 적용 때 정해져 인라인 규칙에 넣으면 plan 에서 목록 전체를 알 수 없다
resource "aws_vpc_security_group_ingress_rule" "alb_from_nat" {
  count             = length(module.vpc.natgw_ids) > 0 ? 1 : 0
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "${module.vpc.nat_public_ips[0]}/32"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "cluster pods via NAT to app names"
}

resource "aws_lb" "this" {
  name               = "nube-dr"
  load_balancer_type = "application"
  subnets            = module.vpc.public_subnets
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "app" {
  for_each    = var.apps
  name        = "dr-${each.key}"
  port        = each.value.port
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id
  # eks:eks-cluster-name 태그는 붙이지 않는다 — 대상 등록 · 해제 · 상태 조회는 태그 조건이 없고(AmazonEKSLoadBalancingPolicy ·
  # AmazonEKSClusterPolicy, 2026-10-21 확인), 붙이면 Auto Mode 가 이 대상 그룹을 고칠 수 있게 된다(ModifyTargetGroup 만 태그 조건)
  health_check {
    path    = each.value.health_path
    port    = each.value.health_port != null ? tostring(each.value.health_port) : "traffic-port"
    matcher = "200"
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.wild.certificate_arn
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "not found"
      status_code  = "404"
    }
  }
}

# Keycloak /admin — 관리 대역이면 넘기고(10 ~ 19), 아니면 403(20). 나머지는 이름대로(100 ~)
# ALB 규칙 하나의 조건 값은 5개까지(이름 1 + 경로 1) — 관리 대역은 규칙마다 3개씩 나눠 담는다
resource "aws_lb_listener_rule" "admin_allow" {
  for_each     = { for i, c in chunklist(var.admin_cidrs, 3) : tostring(i) => c }
  listener_arn = aws_lb_listener.https.arn
  priority     = 10 + tonumber(each.key)
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app["keycloak"].arn
  }
  condition {
    host_header { values = ["keycloak.nube.it.kr"] }
  }
  condition {
    path_pattern { values = ["/admin*"] }
  }
  condition {
    source_ip { values = each.value }
  }
}

moved {
  from = aws_lb_listener_rule.admin_allow
  to   = aws_lb_listener_rule.admin_allow["0"]
}

resource "aws_lb_listener_rule" "admin_deny" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20
  action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "forbidden"
      status_code  = "403"
    }
  }
  condition {
    host_header { values = ["keycloak.nube.it.kr"] }
  }
  condition {
    path_pattern { values = ["/admin*"] }
  }
}

resource "aws_lb_listener_rule" "app" {
  for_each     = var.apps
  listener_arn = aws_lb_listener.https.arn
  priority     = 100 + index(keys(var.apps), each.key)
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app[each.key].arn
  }
  condition {
    host_header { values = ["${each.value.host}.nube.it.kr"] }
  }
}

# ── WAF — 평소 없다. 허용 대역을 넓혀야 할 때만 켜고 로그인 경로에 속도 제한
resource "aws_wafv2_web_acl" "this" {
  count = var.waf_enabled ? 1 : 0
  name  = "nube-dr"
  scope = "REGIONAL"
  default_action {
    allow {}
  }
  rule {
    name     = "login-rate"
    priority = 1
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit              = 300
        aggregate_key_type = "IP"
        scope_down_statement {
          byte_match_statement {
            search_string         = "/realms/"
            positional_constraint = "CONTAINS"
            field_to_match {
              uri_path {}
            }
            text_transformation {
              priority = 0
              type     = "LOWERCASE"
            }
          }
        }
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "login-rate"
      sampled_requests_enabled   = true
    }
  }
  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "nube-dr"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_association" "this" {
  count        = var.waf_enabled ? 1 : 0
  resource_arn = aws_lb.this.arn
  web_acl_arn  = aws_wafv2_web_acl.this[0].arn
}

# ── 이름 전환 — dns_switched=true 로 적용하면 공개 영역의 앱 이름이 ALB 로 간다
resource "aws_route53_record" "app" {
  for_each = var.dns_switched ? var.apps : {}
  zone_id  = data.aws_route53_zone.public.zone_id
  name     = "${each.value.host}.nube.it.kr"
  type     = "A"
  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = false
  }
}
