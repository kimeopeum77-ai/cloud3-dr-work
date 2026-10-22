output "state_bucket" { value = aws_s3_bucket.state.bucket }
output "gh_plan_role_arn" { value = aws_iam_role.gh_plan.arn }
output "gh_apply_role_arn" { value = aws_iam_role.gh_apply.arn }
output "gh_image_role_arn" { value = aws_iam_role.gh_image.arn }
output "human_role_arns" { value = { for k, r in aws_iam_role.human : k => r.arn } }

# 암호문이라 그대로 보여도 된다 — 푸는 법: README "팀원 임시 비밀번호"
output "people_encrypted_passwords" { value = { for k, p in aws_iam_user_login_profile.people : k => p.encrypted_password } }
