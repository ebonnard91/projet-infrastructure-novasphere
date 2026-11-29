# Sécurité — AeroNex (projet NovaSphere)

Ce document décrit où vivent les secrets du projet, comment la chaîne de livraison les protège, et comment les résultats des scans de sécurité sont traités. Il répond à l'exigence « Sécurité » du cahier des charges (section 2) et à la composante E de la notation.

Sommaire : 1. sécurité de la chaîne de livraison · 2. les secrets et où ils vivent · 3. résultats des scans et traitement · 4. politique IAM idéale de l'instance et écart OIDC.

---

## 1. Sécurité de la chaîne de livraison (GitHub Actions)

### 1.1 Vue d'ensemble

Deux workflows portent la chaîne. Chaque contrôle de sécurité est placé **avant** toute action qui touche AWS.

```text
Pull request vers dev ou main  ──►  terraform-pr.yml
   ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐
   │ gitleaks     │  │ checkov      │  │ fmt + validate   │   en parallèle,
   │ (secrets)    │  │ (scan IaC)   │  │ (dev, prod)      │   sans identifiants AWS
   └──────┬───────┘  └──────┬───────┘  └────────┬─────────┘
          └─────────────────┼───────────────────┘
                            ▼  les trois doivent réussir
                 ┌─────────────────────┐
                 │ plan (dev, prod)    │   seul job qui reçoit les identifiants AWS
                 │ → commentaire PR    │
                 └─────────────────────┘

Merge sur main  ──►  terraform-apply.yml
   apply-dev (plan -out puis apply du fichier)
        │
        ▼  approbation d'un relecteur requis (environnement GitHub "prod")
   apply-prod (plan -out puis apply du fichier)
```

| Contrôle | Où | Ce qu'il empêche | Bloquant |
|---|---|---|---|
| gitleaks | `terraform-pr.yml`, job `gitleaks` | un secret commité dans le code ou l'historique | oui |
| checkov | `terraform-pr.yml`, job `checkov` | une ressource AWS mal configurée (SG ouvert, IMDSv1, chiffrement absent…) | oui |
| `fmt -check` / `validate` | `terraform-pr.yml`, job `fmt-validate` | du code mal formé ou invalide qui arrive jusqu'au plan | oui |
| Ordre des jobs (`needs:`) | `terraform-pr.yml`, job `plan` | que du code non vérifié s'exécute avec les identifiants AWS | — |
| Permissions minimales | les deux workflows | qu'un job compromis écrive dans le dépôt | — |
| Environnement `prod` protégé | `terraform-apply.yml`, job `apply-prod` | un déploiement en prod sans relecture humaine | oui |
| Protection de `main` | réglages du dépôt | un merge sans PR, sans relecture ou avec des checks en échec | oui |

### 1.2 gitleaks : détection de secrets

- **Quand** : sur chaque pull request vers `dev` ou `main`.
- **Quoi** : l'action `gitleaks/gitleaks-action@v2` analyse **chaque commit de la PR**, et pas seulement l'état final des fichiers. Le checkout se fait avec `fetch-depth: 0` pour disposer de l'historique.
- **Pourquoi l'historique** : un secret commité puis supprimé dans un commit suivant reste lisible dans Git. Le cahier des charges interdit un secret dans « l'historique Git », pas seulement dans le code.
- **Ce qui est détecté** : clés AWS (`AKIA…`, `ASIA…`), jetons de session, clés privées, mots de passe dans des chaînes de connexion, et les autres motifs de la configuration par défaut de gitleaks.

**Si gitleaks échoue**, la PR ne peut pas être mergée. La procédure :

1. **Considérer le secret comme compromis**, même si la PR n'est pas mergée : le dépôt est public, et le commit est visible dès qu'il est poussé.
2. **Révoquer ou changer le secret** :
   - identifiants du Learner Lab : *End Lab* puis *Start Lab* pour en obtenir de nouveaux, puis mettre à jour les secrets du dépôt ;
   - mot de passe applicatif : changer `DB_PASSWORD_<ENV>` et incrémenter `value_wo_version` dans `secrets.tf`.
3. **Retirer le secret de l'historique** de la branche (réécriture puis `git push --force` sur la branche de travail, jamais sur `main`). C'est l'étape 2 qui protège réellement : un secret publié est réputé connu.

Un faux positif se documente ici, dans la section 3, et s'ignore par un fichier `.gitleaksignore` contenant l'empreinte (*fingerprint*) donnée par gitleaks, jamais en désactivant le job.

### 1.3 checkov : analyse statique du code Terraform

- **Quand** : sur chaque pull request vers `dev` ou `main`.
- **Quoi** : l'action `bridgecrewio/checkov-action@v12` scanne le répertoire `envs/` avec le framework `terraform`.
- **Module de l'équipe inclus** : `download_external_modules: true` fait télécharger et analyser le module appelé par `?ref=vX.Y.Z`. C'est là que se trouvent les Security Groups, le Launch Template et l'ALB, donc l'essentiel des contrôles.
- **Bloquant** : `soft_fail` reste à sa valeur par défaut, `false`. Une règle en échec bloque la PR.

**Traiter un résultat** : deux issues seulement.

1. **Corriger** le code (cas par défaut).
2. **Accepter l'écart**, quand la correction est impossible dans le Learner Lab ou inutile pour le projet. On l'ignore alors **dans le code**, sur la ressource concernée, avec une justification :

   ```hcl
   resource "aws_lb" "this" {
     #checkov:skip=CKV2_AWS_28:Pas de WAF dans le périmètre du projet (coût, Learner Lab)
     ...
   }
   ```

   Puis on reporte l'écart dans le tableau de la section 3. Un `skip` sans ligne dans ce tableau n'est pas accepté en relecture de PR.

### 1.4 Format et validation

`terraform fmt -check` et `terraform validate` tournent sur `envs/dev` et `envs/prod`, avec `init -backend=false`. Ce job **ne reçoit aucun identifiant AWS** : il vérifie la forme du code sans pouvoir toucher à l'infrastructure ni au state.

### 1.5 Ordre des jobs : rien ne touche AWS avant les contrôles

Le job `plan` déclare `needs: [gitleaks, checkov, fmt-validate]`. Les identifiants AWS et les mots de passe ne sont injectés que dans ce job. Conséquence : du code qui contient un secret, une ressource dangereuse ou une erreur de syntaxe n'est jamais exécuté avec les droits du Learner Lab.

### 1.6 Gestion des secrets dans la CI

| Secret | Stockage | Utilisé par | Renouvellement |
|---|---|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | secrets du dépôt | jobs `plan`, `apply-dev`, `apply-prod` | à chaque *Start Lab* (validité 4 h), par le référent AWS |
| `DB_PASSWORD_DEV` | secret du dépôt | `plan (dev)`, `apply-dev` | changement manuel + `value_wo_version` |
| `DB_PASSWORD_PROD` | secret du dépôt | `plan (prod)`, `apply-prod` | idem |
| `OWNER` | **variable** du dépôt (pas un secret) | tous les jobs Terraform | — |

Comment un secret traverse la chaîne sans jamais être écrit :

1. GitHub injecte le secret dans la variable d'environnement `TF_VAR_db_password` du job. Sa valeur est **masquée** (`***`) dans les logs.
2. Terraform le reçoit dans la variable `db_password`, déclarée `ephemeral = true` : elle n'est écrite **ni dans le plan, ni dans le state**.
3. La ressource `aws_ssm_parameter` l'écrit dans Parameter Store via l'argument en écriture seule `value_wo` : la valeur n'est **jamais stockée dans le state**.
4. L'instance la lit au démarrage dans Parameter Store grâce à son profil IAM. Elle ne transite par aucun fichier du dépôt.

**Un secret par environnement, sans repli** : le job de plan choisit le secret par son nom, `secrets[format('DB_PASSWORD_{0}', matrix.env)]`. Si `DB_PASSWORD_PROD` manque, la valeur est vide et le plan échoue. La prod ne reçoit jamais le mot de passe de dev par erreur.

**Pas de `terraform.tfvars` en CI** : les valeurs passent par des variables `TF_VAR_*`. Le fichier `terraform.tfvars` est exclu par `.gitignore` ; seul `terraform.tfvars.example`, sans aucune valeur sensible, est versionné.

### 1.7 Permissions minimales des workflows

| Workflow | Permissions du `GITHUB_TOKEN` | Pourquoi |
|---|---|---|
| `terraform-pr.yml` | `contents: read`, `pull-requests: write` | lire le code ; poster le plan en commentaire |
| `terraform-apply.yml` | `contents: read` | lire le code, rien d'autre |

Règles complémentaires, issues du cahier des charges (section 8) :

- **Jamais de `pull_request_target`**. Ce déclencheur exécute le workflow avec les secrets du dépôt, même pour une PR venant d'un fork : n'importe qui pourrait les exfiltrer.
- **Pas de fork** : l'équipe travaille par branches dans le dépôt. Une PR ouverte depuis un fork ne reçoit aucun secret, donc son plan échoue, ce qui est le comportement voulu.
- **Collaborateurs limités** aux membres de l'équipe et à l'intervenant. Tout collaborateur peut lire les identifiants AWS en modifiant un workflow dans sa branche : l'accès en écriture au dépôt équivaut à l'accès au Learner Lab.

### 1.8 Protection du déploiement en production

L'environnement GitHub `prod` est configuré ainsi (Settings → Environments → prod) :

| Réglage | Valeur | Effet |
|---|---|---|
| Required reviewers | les autres membres de l'équipe | `apply-prod` attend une approbation |
| Prevent self-review | coché | la personne qui a mergé ne peut pas approuver son propre déploiement |
| Allow administrators to bypass | décoché | le propriétaire du dépôt est soumis à la même règle |
| Deployment branches | `main` uniquement | aucune autre branche ne peut déployer en prod |

`apply-prod` dépend de `apply-dev` (`needs:`) : la prod n'est déployée que si le même code s'est appliqué sans erreur en dev.

**Apply à partir du fichier de plan** : chaque job d'apply exécute `terraform plan -out=tfplan` puis `terraform apply tfplan`. L'apply exécute exactement les changements que le plan a affichés dans les logs, sans recalcul.

### 1.9 Protection de la branche `main`

Réglée dans Settings → Branches :

- pull request obligatoire avec **une approbation** (GitHub interdit d'approuver sa propre PR) ;
- approbations annulées par un nouveau push ;
- checks obligatoires : `Secrets (gitleaks)`, `Scan IaC (checkov)`, `fmt et validate (dev|prod)`, `plan (dev|prod)` ;
- pas de force-push, pas de suppression ;
- règle appliquée aussi aux administrateurs.

### 1.10 Accès concurrent au state

Le backend S3 utilise le verrouillage natif (`use_lockfile = true`). Tous les `plan` et `apply` de la CI attendent la libération du verrou jusqu'à 5 minutes (`-lock-timeout=5m`) au lieu d'échouer immédiatement. Les jobs d'apply d'un même environnement sont en plus sérialisés par un groupe `concurrency` GitHub (`tfstate-dev`, `tfstate-prod`).

### 1.11 Limites connues et écarts assumés

| Limite | Risque | Traitement |
|---|---|---|
| Identifiants AWS statiques dans les secrets du dépôt, au lieu d'une fédération OIDC | une fuite donne accès au lab jusqu'à expiration (4 h max) | imposé par le Learner Lab (création de fournisseur OIDC refusée). Le modèle cible est écrit dans `envs/*/ci_oidc_compte_classique.tf.exemple` (voir section 4) |
| Plan publié en commentaire d'une PR sur un dépôt public | expose la structure de l'infrastructure (noms, ARN, CIDR), pas de secret : `db_password` est éphémère et `value_wo` n'apparaît pas dans le plan | accepté : exigé par le cahier des charges, infrastructure détruite entre les sessions |
| Actions tierces référencées par tag majeur (`@v4`), pas par empreinte SHA | un tag déplacé par l'éditeur de l'action change le code exécuté | accepté pour la lisibilité ; actions officielles ou très répandues uniquement |
| L'approbation prod est donnée avant le calcul du plan prod | le relecteur approuve sur la base du plan de la PR, pas du plan au moment du déploiement | accepté : `apply-dev` a validé le même code juste avant ; amélioration possible : job `plan-prod` séparé, plan transmis en artefact |
| Pas de scan sur `push` vers `main` | — | la protection de `main` rend impossible un merge qui n'a pas passé gitleaks et checkov en PR |

### 1.12 Vérifications à montrer au jury

```bash
# Le mot de passe n'est pas dans le state : seule ligne attendue "value_wo": null
# (chercher "password" trouverait le NOM du paramètre, /novasphere/<env>/db_password)
terraform state pull | grep -n '"value_wo"'

# Le secret existe dans Parameter Store, chiffré, sans afficher sa valeur
aws ssm describe-parameters --parameter-filters "Key=Name,Values=/novasphere/dev/db_password"

# Aucun secret dans l'historique Git, en local
gitleaks git --verbose .
```

---

## 2. Les secrets et où ils vivent

### 2.1 Inventaire

| Élément | Secret ? | Où il vit | Écrit par | Lu par |
|---|---|---|---|---|
| Mot de passe applicatif dev | **oui** | secret GitHub `DB_PASSWORD_DEV`, puis Parameter Store `/novasphere/dev/db_password` (`SecureString`, clé gérée `aws/ssm`) | référent AWS (`gh secret set`, valeur générée sans affichage), puis Terraform (`value_wo`) | les instances dev, au démarrage |
| Mot de passe applicatif prod | **oui** | secret GitHub `DB_PASSWORD_PROD`, puis Parameter Store `/novasphere/prod/db_password` | idem | les instances prod, au démarrage |
| Identifiants de session du lab (clé, clé secrète, jeton) | **oui** | `~/.aws/credentials` du référent AWS, et secrets GitHub `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | AWS Academy à chaque Start Lab, recopiés par `scripts/ci-secrets.sh` | les jobs Terraform de la CI |
| Clé privée du certificat HTTPS | **oui** | ACM uniquement : générée et conservée par AWS, jamais exportée | ACM | l'ALB |
| Nom de l'environnement (`dev`, `prod`) | non | `TF_VAR_environment`, puis le script de démarrage par `templatefile` | CI | script de démarrage, pour construire le chemin du paramètre |
| Chemin du paramètre `/novasphere/<env>/db_password` | non | script de démarrage (`templatefile`), state | Terraform | script de démarrage |
| Trigramme `OWNER`, noms de domaine, nom du bucket de state, type d'instance | non | variable du dépôt, `TF_VAR_` des workflows, `terraform.tfvars.example` | équipe | Terraform |

Ce qui ne contient **aucun** secret, et pourquoi :

| Endroit | Garantie |
|---|---|
| Code et historique Git | aucune valeur dans le dépôt ; `terraform.tfvars`, `*.pem`, `.env` exclus par `.gitignore` ; gitleaks bloquant sur chaque PR (section 1.2) |
| Plan et state | `db_password` est déclarée `ephemeral = true`, et `aws_ssm_parameter` l'écrit par l'argument en écriture seule `value_wo` : la valeur n'entre ni dans le plan ni dans le state |
| Script de démarrage (`user_data`) | il reçoit le **nom** de l'environnement et le **chemin** du paramètre, jamais la valeur. Il est donc lisible sans risque dans le Launch Template |
| Logs de CI | les secrets GitHub sont masqués (`***`) ; Terraform n'affiche pas une variable éphémère |
| Instance | la valeur est lue dans une variable shell, testée, puis effacée (`unset`). Elle n'est écrite ni sur disque ni dans la page, et le script ne trace pas ses commandes (pas de `set -x`), donc rien dans `/var/log/cloud-init-output.log` |

Un secret par environnement : la prod lit `/novasphere/prod/…`, jamais le chemin de dev. Une précondition sur `aws_ssm_parameter` refuse un `environment` différent du nom du répertoire (`envs/dev` ou `envs/prod`).

### 2.2 Preuve de lecture sans affichage

La page servie par l'ALB indique seulement l'état de la lecture : `Secret applicatif : lu depuis Parameter Store`, ou `ERREUR : lecture impossible`. Vérifications complémentaires, qui n'affichent jamais la valeur :

```bash
# Le paramètre existe et il est chiffré (sans --with-decryption : pas de valeur)
aws ssm get-parameter --name /novasphere/dev/db_password --query "Parameter.[Name,Type,Version]"

# Le state ne contient pas la valeur : attribut en écriture seule, seule ligne attendue "value_wo": null
terraform -chdir=envs/dev state pull | grep -n '"value_wo"'

# Le script de démarrage ne contient que le chemin du paramètre
LT=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names novasphere-dev-web-asg \
      --query "AutoScalingGroups[0].LaunchTemplate.LaunchTemplateId" --output text)
aws ec2 describe-launch-template-versions --launch-template-id "$LT" --versions '$Latest' \
  --query "LaunchTemplateVersions[0].LaunchTemplateData.UserData" --output text | base64 -d | grep -n ssm
```

### 2.3 Changer un secret

- **Mot de passe applicatif** : nouvelle valeur dans `DB_PASSWORD_<ENV>` (`openssl rand -base64 24 | tr -d '\n' | gh secret set DB_PASSWORD_DEV`), puis incrémenter `value_wo_version` dans `secrets.tf` : c'est ce changement de version qui fait réécrire le paramètre. Les instances lisent la nouvelle valeur à leur prochain lancement (`aws autoscaling start-instance-refresh`).
- **Identifiants du lab** : End Lab puis Start Lab, puis `scripts/ci-secrets.sh`.

## 3. Résultats des scans et traitement

**Dernier run vérifié** : `terraform-pr` #17, le 29/11/2026, sur le commit `f7749b9` (branche `fix/alignement-envs`).

| Job | Résultat |
|---|---|
| `Secrets (gitleaks)` | **succès** : aucune fuite détectée dans les commits de la PR |
| `Scan IaC (checkov)` | **succès** : aucune règle en échec hors des écarts acceptés ci-dessous (scan de `envs/` et du module de l'équipe `v1.0.0`) |
| `fmt et validate (dev)`, `(prod)` | succès |

Dans ce run, les jobs `plan` ont échoué dès `terraform init`, avant tout scan. Cette étape dépend des identifiants de session du lab, valables 4 h : il faut relancer le run après un Start Lab et `scripts/ci-secrets.sh`.

**À faire avant le gel** : scanner tout l'historique du dépôt en local, au-delà des seuls commits de chaque PR, avec `gitleaks git --verbose .`, et reporter le résultat ici (date, commit, nombre de fuites).

Chaque règle checkov écartée l'est **dans le code**, sur la ressource, avec sa justification (`#checkov:skip=<ID>:<raison>`). Le tableau reprend chacune d'elles :

| Outil | Règle | Ressource | Décision (corrigé / accepté) | Justification |
|---|---|---|---|---|
| checkov | `CKV_TF_1` (source de module sans empreinte de commit) | `module.vpc` (registre, `version = "6.8.0"`) et `module.web_stack` (`?ref=v1.0.0`), dev et prod | accepté | Versions figées : version exacte du registre, et tag du module de l'équipe qui n'est jamais déplacé (CONTRIBUTING.md, section 6). Une empreinte SHA rendrait les montées de version illisibles en relecture. |
| checkov | `CKV2_AWS_12` (SG par défaut du VPC qui laisse passer du trafic) | `module.vpc.aws_vpc.this` (dev, prod) | accepté (faux positif) | Le module adopte le SG par défaut (`manage_default_security_group = true`) et lui retire toutes les règles (`default_security_group_ingress` et `_egress` vides, écrits explicitement dans `network.tf`). checkov ne suit pas ce lien à l'intérieur du module. Vérifiable après apply : `aws ec2 describe-security-groups --filters Name=vpc-id,Values=<vpc> Name=group-name,Values=default` ne renvoie aucune règle. |
| checkov | `CKV_AWS_130` (subnet qui attribue une IP publique au lancement) | `module.vpc.aws_subnet.public` (dev, prod) | accepté | Pas de NAT Gateway (coût du lab) : les instances sont en subnet public et ont besoin d'une IP publique pour joindre SSM et les dépôts de paquets. Aucune entrée directe : le SG web n'accepte que le SG de l'ALB. Correction hors lab : subnets privés + NAT Gateway (voir ARCHITECTURE.md). |
| checkov | `CKV_AWS_337` (paramètre SSM sans clé KMS gérée par le client) | `aws_ssm_parameter.db_password` (dev, prod) | accepté | Chiffré par la clé gérée `aws/ssm`. Une clé KMS dédiée est facturée au mois et sa politique demande des droits IAM refusés dans le lab. Sur un compte classique : CMK, et `kms:Decrypt` dans le rôle d'instance (section 4). |
| checkov | `CKV_AWS_260` (entrée depuis 0.0.0.0/0 sur le port 80) | `aws_vpc_security_group_ingress_rule.alb_http` (module) | accepté | Le listener 80 ne sert aucun contenu : il répond par une redirection 301 vers HTTPS. Le fermer casserait l'accès des visiteurs qui tapent l'adresse sans `https://`. |
| checkov | `CKV_AWS_260` | `aws_vpc_security_group_ingress_rule.web_from_alb` (module) | accepté (faux positif) | La source de la règle est le security group de l'ALB (`referenced_security_group_id`), pas 0.0.0.0/0. |
| checkov | `CKV_AWS_91` (journaux d'accès de l'ALB désactivés) | `aws_lb.this` (module) | accepté | Ils demandent un bucket S3 dédié avec une politique de bucket, et la ressource `aws_s3_bucket` est refusée dans le lab. |
| checkov | `CKV_AWS_150` (protection contre la suppression de l'ALB désactivée) | `aws_lb.this` (module) | accepté | L'infrastructure est détruite à la fin de chaque session : la protection bloquerait `terraform destroy`. |
| checkov | `CKV2_AWS_28` (ALB sans WAF) | `aws_lb.this` (module) | accepté | WAF facturé, hors périmètre d'un site vitrine statique dans le lab. |
| checkov | `CKV_AWS_378` (target group en HTTP) | `aws_lb_target_group.this` (module) | accepté | Le TLS se termine sur l'ALB. Le trafic ALB vers instances reste dans le VPC, et le SG web n'accepte que le SG de l'ALB. |
| gitleaks | aucune règle déclenchée | commits des PR (run #17) | — | Aucun `.gitleaksignore` : aucun faux positif à justifier. Scan complet de l'historique en local : voir ci-dessus. |

## 4. Politique IAM idéale de l'instance et écart OIDC

### 4.1 Rôle de l'instance

Dans le Learner Lab, la création de rôles IAM est refusée : les instances reçoivent le profil précréé `LabInstanceProfile` (rôle `LabRole`). C'est un rôle large, prévu pour tous les exercices du lab. Le rôle idéal est écrit, au format Terraform, dans `envs/<env>/iam_compte_classique.tf.exemple` (non appliqué) :

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "LectureSecretEnvironnement",
      "Effect": "Allow",
      "Action": "ssm:GetParameter",
      "Resource": "arn:aws:ssm:us-east-1:<compte>:parameter/novasphere/<env>/db_password"
    }
  ]
}
```

S'y ajoutent la politique gérée `AmazonSSMManagedInstanceCore`, pour Session Manager, et une relation de confiance limitée au service `ec2.amazonaws.com`. Aucun `kms:Decrypt` n'est nécessaire tant que le paramètre est chiffré par la clé gérée `aws/ssm`, dont la politique autorise le déchiffrement via SSM pour les identités du compte. Avec une clé KMS dédiée, on ajouterait `kms:Decrypt` sur cette clé, sous la condition `kms:ViaService = ssm.us-east-1.amazonaws.com`.

| | `LabInstanceProfile` (lab) | Rôle idéal (`iam_compte_classique.tf.exemple`) |
|---|---|---|
| Secrets lisibles | tous les paramètres du compte, y compris le secret de **l'autre** environnement | le seul paramètre `/novasphere/<env>/db_password` de son environnement |
| Autres droits | large accès aux services du lab (EC2, S3…) | aucun, hors agent SSM |
| Rôles distincts dev / prod | non, le même profil partout | oui, `novasphere-web-dev` et `novasphere-web-prod` |
| Conséquence d'une instance compromise | accès étendu au compte du lab | lecture d'un seul secret |

Ce qui limite le risque dans le lab : IMDSv2 obligatoire avec un saut maximum de 1, ce qui empêche le vol des identifiants du profil par SSRF. Le SG web n'accepte rien d'autre que l'ALB, aucun port SSH n'est ouvert, et l'infrastructure est détruite entre les sessions.

### 4.2 Identifiants de la CI : statiques (lab) contre OIDC (compte classique)

La fédération OIDC est impossible dans le lab, où la création du fournisseur est refusée. Le modèle cible est écrit dans `envs/<env>/ci_oidc_compte_classique.tf.exemple` (non appliqué).

| | Lab : identifiants de session dans les secrets du dépôt | Compte classique : rôle OIDC |
|---|---|---|
| Ce qui est stocké dans GitHub | clé d'accès, clé secrète et jeton de session du référent AWS | rien : seulement l'ARN du rôle, qui n'est pas un secret |
| Obtention des identifiants | recopiés à la main à chaque Start Lab (`scripts/ci-secrets.sh`) | le job demande un jeton OIDC à GitHub (`permissions: id-token: write`) et l'échange auprès de STS (`AssumeRoleWithWebIdentity`) |
| Durée de vie | 4 h, pour toute la session du lab | 1 h au plus, pour un seul job |
| Qui peut s'en servir | quiconque lit les secrets du dépôt : tout collaborateur, en modifiant un workflow | uniquement un workflow de **ce** dépôt, dans un contexte autorisé par la condition `sub` du rôle (`environment:<env>`, `pull_request`, `main`) |
| Droits | ceux du référent dans le lab (`LabRole`) | ceux du rôle `novasphere-ci-<env>` : state de l'environnement, région `us-east-1`, chemin SSM de l'environnement |
| Fuite | utilisable par n'importe qui jusqu'à expiration | un jeton volé expire vite et ne peut pas être rejoué hors de GitHub Actions |
| Rotation | manuelle, à chaque Start Lab | automatique, à chaque job |

Passer à OIDC sur un compte classique : appliquer le fichier `.exemple` une fois avec des droits d'administrateur, ajouter `id-token: write` aux workflows, remplacer les variables `AWS_*` par l'action `aws-actions/configure-aws-credentials` avec `role-to-assume`, puis supprimer les secrets `AWS_*` du dépôt. Les étapes sont détaillées en fin de fichier.
