#!/usr/bin/env bash
# 프로젝트 종료 — AWS 의 DR · 백업 자원을 모두 지운다. 되돌릴 수 없다
# 계정 주인이 관리자 PC(WSL)에서, 관리자 프로필(dr · bk)로 실행한다. GitHub Actions 에는 이만한 권한을 주지 않는다
#
#   dr/teardown.sh          지울 목록만 보여 준다(terraform plan -destroy, DRS 원본 서버 목록)
#   dr/teardown.sh --yes    정말 지운다 — 'destroy' 를 입력해야 시작한다
#
# 순서: DRS 원본 서버 → site-apps → site → dr-base → backup
#   bootstrap-dr(state 버킷 · GitHub 역할 · 예산 · 팀원 IAM)은 남긴다 — 마지막에 손으로(맨 아래 안내)
# 지우기 잠금(prevent_destroy)은 임시 사본에서만 풀고, 버킷 · 저장소 · 영역은 비우며 지운다(force_destroy · force_delete)
#   덤프 버킷의 Object Lock 은 GOVERNANCE 여야 비울 수 있다(COMPLIANCE 면 보존 기간이 끝날 때까지 못 지운다)
# 변수: 저장소 변수(gh variable)가 원본이다 — apply.ps1 · dr-plan · dr-site 와 같은 값(gh auth login 필요)
set -euo pipefail

cd "$(dirname "$0")/terraform"
REGION=ap-northeast-2
REPO=kimeopeum77-ai/cloud3-dr-work
YES=false
[ "${1:-}" = "--yes" ] && YES=true
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

gv() { gh variable get "$1" -R "$REPO" 2>/dev/null || printf '%s' "${2:-}"; }   # 저장소 변수(없으면 둘째 인자)
command -v gh >/dev/null || { echo "gh 가 없다 — 저장소 변수를 읽으려면 GitHub CLI 가 필요하다"; exit 1; }
gv ONPREM_CA_CERT > "$WORK/ca.crt"
export TF_VAR_alert_email=$(gv ALERT_EMAIL) TF_VAR_ca_cert_file="$WORK/ca.crt"
rootvars() {   # 루트 이름 → 그 루트의 TF_VAR_*(선언하지 않은 루트는 Terraform 이 무시한다)
  export TF_VAR_profile=dr TF_VAR_account_id=$(gv DR_ACCOUNT_ID)
  case $1 in
    backup)  export TF_VAR_profile=bk TF_VAR_account_id=$(gv BK_ACCOUNT_ID) TF_VAR_dr_account_id=$(gv DR_ACCOUNT_ID) \
               TF_VAR_lock_mode=$(gv BK_LOCK_MODE GOVERNANCE) TF_VAR_restore_read_enabled=$(gv BK_RESTORE_READ_ENABLED false) ;;
    dr-base) export TF_VAR_onprem_egress_cidrs=$(gv ONPREM_EGRESS_CIDRS '[]') TF_VAR_kms_admin_users=$(gv KMS_ADMIN_USERS '[]') ;;
    site)    export TF_VAR_admin_cidrs=$(gv ADMIN_CIDRS '[]') TF_VAR_allowed_cidrs=$(gv ALLOWED_CIDRS '[]') \
               TF_VAR_eks_admin_principal_arns=$(gv EKS_ADMIN_ARNS '[]') TF_VAR_eks_viewer_users=$(gv EKS_VIEWER_USERS '[]') ;;
  esac
}

echo "== DRS 원본 서버(DR 계정)"
ids=$(aws drs describe-source-servers --profile dr --region $REGION --query 'items[].sourceServerID' --output text)
echo "${ids:-(없음)}"

if $YES; then
  read -rp "모두 지운다. 되돌릴 수 없다. 'destroy' 를 입력: " ok
  [ "$ok" = destroy ] || { echo "멈춤"; exit 1; }
  for id in $ids; do
    aws drs disconnect-source-server --source-server-id "$id" --profile dr --region $REGION >/dev/null || true
    aws drs delete-source-server --source-server-id "$id" --profile dr --region $REGION || echo "  $id 삭제 실패 — 콘솔에서 확인"
  done
fi

for root in site-apps site dr-base backup; do
  echo "== $root"
  # 임시 사본에서만 지우기 잠금을 풀고, 비어 있지 않은 버킷 · 저장소 · 영역도 지울 수 있게 한다(저장소의 .tf 는 그대로)
  cp -r "$root" "$WORK/$root"
  sed -i -E '/lifecycle[[:space:]]*\{[[:space:]]*prevent_destroy[[:space:]]*=[[:space:]]*true[[:space:]]*\}/d' "$WORK/$root"/*.tf
  sed -i -E 's/^(resource "aws_s3_bucket" "[^"]+" \{)$/\1\n  force_destroy = true/;
             s/^(resource "aws_ecr_repository" "[^"]+" \{)$/\1\n  force_delete = true/;
             s/^(resource "aws_route53_zone" "[^"]+" \{)$/\1\n  force_destroy = true/' "$WORK/$root"/*.tf
  # 이미 force_destroy 를 가진 자원은 두 번 들어가지 않게 — 같은 블록의 두 번째 줄을 지운다
  awk '/^resource /{seen=0} /^  force_destroy = true$/{if(seen++)next} {print}' "$WORK/$root/main.tf" > "$WORK/x" && mv "$WORK/x" "$WORK/$root/main.tf"
  (
    cd "$WORK/$root"
    terraform init -input=false -backend-config="profile=dr" >/dev/null
    if [ -z "$(terraform state list 2>/dev/null)" ]; then echo "  자원 없음 — 건너뜀"; exit 0; fi
    rootvars "$root"; args=(-input=false)
    if $YES; then
      # force_destroy · force_delete 는 state 에 들어가야 destroy 가 따른다 — 그 자원만 먼저 적용(다른 변경은 하지 않는다)
      targets=()
      for a in $(terraform state list | grep -E '^(module\.[^.]+\.)?aws_(s3_bucket|ecr_repository|route53_zone)\.[^.]+$'); do targets+=(-target="$a"); done
      [ ${#targets[@]} -gt 0 ] && terraform apply -auto-approve "${args[@]}" "${targets[@]}"
      terraform destroy -auto-approve "${args[@]}"
    else
      terraform plan -destroy "${args[@]}" -no-color | grep -E '^  # |Plan:' || true
    fi
  )
done

cat <<'EOF'

== 남은 것(손으로)
- KMS 키: 삭제 대기(30일) 뒤 저절로 지워진다. 그동안 요금 없음
- bootstrap-dr(state 버킷 · GitHub OIDC 역할 · 예산 경보 · 팀원 IAM 사용자):
    cd dr/terraform/bootstrap-dr && terraform init -backend-config="profile=dr" && terraform state pull > ~/bootstrap.tfstate
    (state 버킷을 지우므로 로컬 state 로 옮긴 뒤) terraform destroy
- GitHub 저장소 변수 PLAN_ROLE_ARN · APPLY_ROLE_ARN · IMAGE_ROLE_ARN, 비밀 GITOPS_TOKEN 지우기
- 계정 자체를 닫으려면(가장 확실하다 — 남은 것이 모두 사라진다): 각 계정 콘솔 → 계정 → 계정 해지
- 온프레미스 db-b 의 DRS 에이전트: /var/lib/aws-replication-agent/ 아래 제거 스크립트(uninstall)
EOF
$YES || echo "(지울 목록만 보였다. 정말 지우려면 --yes)"
