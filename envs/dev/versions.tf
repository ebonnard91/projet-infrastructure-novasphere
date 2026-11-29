terraform {
  required_version = ">= 1.14" # Exiger Terraform en version 1.14 ou supérieure

  required_providers {
    aws = {
      source  = "hashicorp/aws" # Utiliser le provider AWS officiel de HashiCorp
      version = "~> 6.0"        # Autoriser les versions 6... du provider AWS
    }
  }
}

provider "aws" {
  region = var.aws_region # Définir la région AWS à partir de la variable

  default_tags {
    tags = {
      Project     = "NovaSphere"    # Identifier le projet
      ManagedBy   = "Terraform"     # Indiquer l'outil de gestion de l'infrastructure
      Owner       = var.owner       # Identifier le référent AWS
      Environment = var.environment # Identifier l'environnement DEV ou PROD
    }
  }
}
