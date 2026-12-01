# Recherche de l'AMI
data "aws_ami" "debian" {
  most_recent = true            # Sélectionner l'AMI la plus récente
  owners      = [var.ami_owner] # Limiter la recherche au propriétaire défini

  filter {
    name   = "name"         # Filtrer les AMI par nom
    values = [var.ami_name] # Rechercher les images correspondant au nom défini
  }

  filter {
    name   = "virtualization-type"         # Filtrer par type de virtualisation
    values = [var.ami_virtualization_type] # Sélectionner le type de virtualisation défini
  }
}
##TEST