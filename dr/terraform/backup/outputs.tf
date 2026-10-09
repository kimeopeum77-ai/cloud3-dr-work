output "dump_bucket" { value = aws_s3_bucket.dump.bucket }
output "trust_anchor_arn" { value = aws_rolesanywhere_trust_anchor.ca.arn }
output "profile_arn" { value = aws_rolesanywhere_profile.servers.arn }
output "dump_put_role_arn" { value = aws_iam_role.dump_put.arn }
