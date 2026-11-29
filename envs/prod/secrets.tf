variable "db_password" {
  description = "Mot de passe applicatif, fourni par TF_VAR_db_password"
  type        = string
  ephemeral   = true
}

resource "aws_ssm_parameter" "db_password" {
  #checkov:skip=CKV_AWS_337:Chiffre par la cle geree aws/ssm ; une cle KMS dediee (CMK) est hors perimetre du Learner Lab (cout, IAM verrouille)
  name             = "/novasphere/${var.environment}/db_password"
  type             = "SecureString"
  value_wo         = var.db_password
  value_wo_version = 1

  # Le code est le meme dans envs/dev et envs/prod : ce garde-fou empeche
  # qu'un environment=dev lance depuis envs/prod (ou l'inverse) ecrive ou
  # fasse lire le secret de l'autre environnement.
  lifecycle {
    precondition {
      condition     = basename(abspath(path.root)) == var.environment
      error_message = "environment doit correspondre au repertoire (envs/dev ou envs/prod)."
    }
  }
}

# Role d'instance : profil precree LabInstanceProfile (Learner Lab, IAM verrouille).
# Version au moindre privilege pour un compte classique : iam_compte_classique.tf.exemple
