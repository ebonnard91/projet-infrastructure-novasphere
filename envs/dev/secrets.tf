variable "db_password" {
  description = "Mot de passe applicatif, fourni par TF_VAR_db_password"
  type        = string # Définir le mot de passe comme une chaîne de caractères
  ephemeral   = true   # Ne pas stocker le mdp dans le state et les plans Terraform
}

resource "aws_ssm_parameter" "db_password" {
  #checkov:skip=CKV_AWS_337:Chiffre par la cle geree aws/ssm ; une cle KMS dediee (CMK) est hors perimetre du Learner Lab (cout, IAM verrouille), voir SECURITE.md section 3
  name             = "/novasphere/${var.environment}/db_password" # Définir un chemin SSM spécifique à chaque environnement
  type             = "SecureString"                               # Stocker le paramètre chiffré
  value_wo         = var.db_password                              # Transmettre le mdp sans l'enregistrer dans le state Terraform
  value_wo_version = 1                                            # Définir la version du mdp

  lifecycle { # Empêcher l'accès au secret d'un autre environnement
    precondition {
      condition     = basename(abspath(path.root)) == var.environment                        # Vérifier la correspondance entre le répertoire et l'environnement
      error_message = "environment doit correspondre au repertoire (envs/dev ou envs/prod)." # Afficher une erreur en cas d'incohérence
    }
  }
}