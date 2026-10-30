output "dump_bucket" { value = aws_s3_bucket.dump.bucket }
output "trust_anchor_arn" { value = aws_rolesanywhere_trust_anchor.ca.arn }
output "profile_arn" { value = aws_rolesanywhere_profile.servers.arn }
output "dump_put_role_arn" { value = aws_iam_role.dump_put.arn }
output "restore_read_role_arn" { value = one(aws_iam_role.restore_read[*].arn) } # 되돌리기 때만(restore_read_enabled)
output "sec_backup_role_arn" { value = aws_iam_role.sec_backup.arn }
output "longhorn_backup_role_arn" { value = aws_iam_role.longhorn_backup.arn }
