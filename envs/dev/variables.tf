# Fichier identique dans envs/dev et envs/prod : les differences entre
# environnements sont portees par les valeurs (terraform.tfvars en local,
# TF_VAR_ dans les jobs de CI), jamais par le code.

variable "aws_region" {
  description = "Region AWS de deploiement"
  type        = string
  default     = "us-east-1"
}

variable "owner" {
  description = "Trigramme du referent AWS, utilise pour nommer et tagger les ressources"
  type        = string

  validation {
    condition     = can(regex("^[a-z]{3}$", var.owner))
    error_message = "Le trigramme doit etre compose de 3 lettres minuscules."
  }
}

variable "environment" {
  description = "Nom de l'environnement, egal au nom du repertoire (dev ou prod)"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "instance_type" {
  description = "Type des instances EC2 (dev : t3.micro, prod : t3.small)"
  type        = string
}

variable "desired_capacity" {
  description = "Nombre d'instances souhaite dans l'Auto Scaling Group"
  type        = number
  default     = 2

  validation {
    condition     = var.desired_capacity >= 2 && var.desired_capacity <= 4
    error_message = "La capacite doit etre comprise entre 2 et 4."
  }
}

variable "instance_profile_name" {
  description = "Profil d'instance des serveurs web. Learner Lab : LabInstanceProfile, precree (creation de roles IAM refusee)."
  type        = string
  default     = "LabInstanceProfile"
}

variable "domain_name" {
  description = "Nom de domaine public de l'application (dev : dev.aero-nex.fr, prod : app.aero-nex.fr)"
  type        = string
}
