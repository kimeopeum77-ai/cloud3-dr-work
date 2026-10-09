output "cluster_name" { value = module.eks.cluster_name }
output "data_subnet_ids" { value = module.vpc.database_subnets }
output "db_security_group_id" { value = aws_security_group.db.id }
output "private_zone_id" { value = aws_route53_zone.private.zone_id }
output "alb_dns_name" { value = aws_lb.this.dns_name }
output "target_group_arns" { value = { for k, t in aws_lb_target_group.app : k => t.arn } }
output "cleanroom_subnet_id" { value = var.cleanroom_enabled ? module.cleanroom[0].private_subnets[0] : null }
