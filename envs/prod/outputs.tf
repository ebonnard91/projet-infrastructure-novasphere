output "alb_dns_name" {
  description = "Nom DNS du Load Balancer, cible du CNAME applicatif chez le registrar"
  value       = module.web_stack.alb_dns_name # Récupérer le nom DNS de l'ALB pour configurer le CNAME
}

output "application_url" {
  description = "URL publique de l'application"
  value       = "https://${var.domain_name}" # Construire l'URL HTTPS de l'application
}

output "vpc_id" {
  description = "ID du VPC de l'environnement"
  value       = module.vpc.vpc_id # Récupérer l'identifiant du VPC créé
}

output "target_group_arn" {
  description = "ARN du target group"
  value       = module.web_stack.target_group_arn # Récupérer l'ARN du Target Group associé à l'ALB
}

output "autoscaling_group_name" {
  description = "Nom de l'Auto Scaling Group"
  value       = module.web_stack.autoscaling_group_name # Récupérer le nom du groupe Auto Scaling
}

output "acm_validation_records" {
  description = "CNAME a creer chez le registrar pour valider le certificat ACM"
  value       = module.web_stack.acm_validation_records # Récupérer les enregistrements DNS nécessaires pour la validation du certificat ACM
}
