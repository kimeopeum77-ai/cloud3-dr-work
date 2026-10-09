output "kms_key_arn" { value = aws_kms_key.drs.arn }
output "staging_subnet_id" { value = module.staging_vpc.public_subnets[0] }
output "public_zone_name_servers" {
  description = "도메인 등록처(국내 대행사)의 네임서버 칸에 이 네 개를 넣는다(D-5)"
  value       = aws_route53_zone.public.name_servers
}
output "trust_anchor_arn" { value = aws_rolesanywhere_trust_anchor.ca.arn }
output "profile_arn" { value = aws_rolesanywhere_profile.servers.arn }
output "ra_role_arns" { value = { for k, r in aws_iam_role.ra : k => r.arn } }
output "ecr_repository_url" { value = aws_ecr_repository.compweb.repository_url }
output "recovered_db_instance_profile" { value = aws_iam_instance_profile.recovered_db.name }
