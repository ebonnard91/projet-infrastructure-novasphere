module "vpc" {
  #checkov:skip=CKV_TF_1:Version exacte du registry, voir SECURITE.md section 3
  #checkov:skip=CKV2_AWS_12:Faux positif, SG par defaut adopte par le module sans aucune regle (lignes default_security_group ci-dessous), voir SECURITE.md section 3
  #checkov:skip=CKV_AWS_130:Pas de NAT Gateway, IP publique requise pour SSM et les depots ; entrees limitees a l'ALB par le SG web, voir SECURITE.md section 3
  source  = "terraform-aws-modules/vpc/aws" # Utiliser le module VPC officiel
  version = "6.8.0"                         # Fixer la version du module

  name = "${var.project_name}-${var.environment}" # Nommer le VPC selon le projet et l'environnement
  cidr = var.vpc_cidr                             # Définir la plage IP privée du VPC

  azs            = var.availability_zones # Répartir le VPC sur les zones définies
  public_subnets = var.public_subnets     # Créer les sous-réseaux publics définis

  enable_nat_gateway      = var.enable_nat_gateway      # Activer ou désactiver la NAT Gateway
  map_public_ip_on_launch = var.map_public_ip_on_launch # Attribuer ou non une IP publique aux instances

  # Configuration du Security Group par défaut du VPC
  manage_default_security_group  = true # Gérer le Security Group par défaut
  default_security_group_ingress = []   # Interdire les connexions entrantes
  default_security_group_egress  = []   # Interdire les connexions sortantes
}
