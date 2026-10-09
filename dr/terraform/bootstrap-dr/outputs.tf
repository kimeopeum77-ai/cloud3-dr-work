output "state_bucket" { value = aws_s3_bucket.state.bucket }
output "gh_plan_role_arn" { value = aws_iam_role.gh_plan.arn }
output "gh_apply_role_arn" { value = aws_iam_role.gh_apply.arn }
output "gh_image_role_arn" { value = aws_iam_role.gh_image.arn }
output "human_role_arns" { value = { for k, r in aws_iam_role.human : k => r.arn } }
