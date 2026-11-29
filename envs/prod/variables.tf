
# Conserver un code identique dans DEV et PROD
# Gérer les différences avec terraform.tfvars ou TF_VAR_

variable "aws_region" {
  description = "Region AWS de deploiement"
  type        = string # Définir la variable comme une chaîne de caractères
  default     = "us-east-1" # Définir la région AWS par défaut
}

variable "owner" {
  description = "Trigramme du referent AWS, utilise pour nommer et tagger les ressources"
  type        = string # Définir le trigramme comme une chaîne de caractères

  validation {
    condition     = can(regex("^[a-z]{3}$", var.owner)) # Vérifier que le trigramme contient exactement trois lettres minuscules
    error_message = "Le trigramme doit etre compose de 3 lettres minuscules." # Afficher un message en cas de valeur invalide
  }
}

variable "environment" {
  description = "Nom de l'environnement, egal au nom du repertoire (dev ou prod)"
  type        = string # Définir le nom de l'environnement comme une chaîne de caractères

  validation {
    condition     = contains(["dev", "prod"], var.environment) # Autoriser uniquement les environnements dev et prod
    error_message = "environment doit valoir dev ou prod." # Afficher une erreur si l'environnement est invalide
  }
}

variable "instance_type" {
  description = "Type des instances EC2"
  type        = string
  default     = "t3.micro" # Utiliser des instances t3.micro par défaut
}

variable "desired_capacity" {
  description = "Nombre d'instances souhaite dans l'Auto Scaling Group"
  type        = number # Définir la capacité comme une valeur numérique
  default     = 2 # Prévoir deux instances EC2 par défaut

  validation {
    condition     = var.desired_capacity >= 2 && var.desired_capacity <= 4 # Autoriser une capacité comprise entre 2 et 4 instances
    error_message = "La capacite doit etre comprise entre 2 et 4." # Afficher une erreur si la capacité est invalide
  }
}

variable "instance_profile_name" {
  description = "Profil d'instance des serveurs web. Learner Lab : LabInstanceProfile, precree (creation de roles IAM refusee)."
  type        = string # Définir le nom du profil IAM comme une chaîne de caractères
  default     = "LabInstanceProfile" # Utiliser le profil IAM précréé du Learner Lab
}

variable "domain_name" {
  description = "Nom de domaine public de l'application (dev : dev.aero-nex.fr, prod : app.aero-nex.fr)"
  type        = string
  default     = "dev.aero-nex.fr" # Utiliser le domaine DEV par défaut
}

variable "ami_owner" {
  description = "Identifiant du compte AWS propriétaire de l'AMI"
  type        = string
  default     = "136693071363" # Utiliser le compte AWS officiel de Debian
}

variable "ami_name" {
  description = "Nom de l'AMI à rechercher"
  type        = string
  default     = "debian-12-amd64-*" # Rechercher les AMI Debian 12 en architecture 64 bits
}

variable "ami_virtualization_type" {
  description = "Type de virtualisation de l'AMI"
  type        = string
  default     = "hvm" # Utiliser la virtualisation HVM
}

variable "project_name" {
  description = "Nom du projet"
  type        = string
  default     = "novasphere" # Définir le nom du projet par défaut
}

variable "vpc_cidr" {
  description = "Plage d'adresses IP privées du VPC"
  type        = string
  default     = "10.0.0.0/16" # Définir la plage IP par défaut
}

variable "availability_zones" {
  description = "Zones de disponibilité AWS"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"] # Utiliser deux zones de disponibilité
}

variable "public_subnets" {
  description = "Plages IP des sous-réseaux publics"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"] # Définir deux sous-réseaux publics
}

variable "enable_nat_gateway" {
  description = "Activation de la NAT Gateway"
  type        = bool
  default     = false # Désactiver la NAT Gateway pour limiter les coûts
}

variable "map_public_ip_on_launch" {
  description = "Attribution automatique d'IP publiques"
  type        = bool
  default     = true # Autoriser les IP publiques sur les instances
}
