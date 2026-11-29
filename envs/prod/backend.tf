terraform {
  backend "s3" {
    bucket       = "novasphere-tfstate-miz"            # Définir le bucket S3 du state Terraform
    key          = "novasphere/prod/terraform.tfstate" # Définir le chemin du state PROD
    region       = "us-east-1"                         # Sélectionner la région AWS
    encrypt      = true                                # Activer le chiffrement du state
    use_lockfile = true                                # Verrouiller le state pendant les opérations Terraform
  }
}