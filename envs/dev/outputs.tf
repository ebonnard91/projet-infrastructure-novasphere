output "alb_dns_name" {
  description = "Nom DNS du Load Balancer, cible du CNAME applicatif chez le registrar"
  value       = module.web_stack.alb_dns_name
}

output "application_url" {
  description = "URL publique de l'application"
  value       = "https://${var.domain_name}"
}

output "vpc_id" {
  description = "ID du VPC de l'environnement"
  value       = module.vpc.vpc_id
}

output "target_group_arn" {
  description = "ARN du target group"
  value       = module.web_stack.target_group_arn
}

output "autoscaling_group_name" {
  description = "Nom de l'Auto Scaling Group"
  value       = module.web_stack.autoscaling_group_name
}

output "acm_validation_records" {
  description = "CNAME a creer chez le registrar pour valider le certificat ACM"
  value       = module.web_stack.acm_validation_records
}
