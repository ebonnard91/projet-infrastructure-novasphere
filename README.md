# AeroNex — infrastructure NovaSphere sur AWS

Site vitrine AeroNex servi en HTTPS par un Application Load Balancer et un groupe d'auto-scaling, en deux environnements (`dev`, `prod`), déployé par Terraform et GitHub Actions dans le Learner Lab du référent AWS (`us-east-1`).

| Environnement | URL | State |
|---|---|---|
| dev | https://dev.aero-nex.fr | `s3://novasphere-tfstate-miz/novasphere/dev/terraform.tfstate` |
| prod | https://app.aero-nex.fr | `s3://novasphere-tfstate-miz/novasphere/prod/terraform.tfstate` |

Autres documents : [ARCHITECTURE.md](ARCHITECTURE.md) (schéma, décisions), [SECURITE.md](SECURITE.md) (secrets, IAM, scans), [CONTRIBUTING.md](CONTRIBUTING.md) (règles d'équipe), [CADRAGE.md](CADRAGE.md), [RESTE_A_FAIRE.md](RESTE_A_FAIRE.md).

Ce document permet de tout déployer de zéro, puis de tout détruire. Les étapes 1 à 3 se font **une seule fois** ; l'étape 4 **à chaque Start Lab**.

---

## Sommaire

0. [Prérequis](#0-prérequis)
1. [Identifiants AWS du lab](#1-identifiants-aws-du-lab)
2. [Bucket du state (une fois par lab)](#2-bucket-du-state-une-fois-par-lab)
3. [Réglages du dépôt GitHub (une fois)](#3-réglages-du-dépôt-github-une-fois)
4. [Secrets de session de la CI (à chaque Start Lab)](#4-secrets-de-session-de-la-ci-à-chaque-start-lab)
5. [Déployer](#5-déployer)
6. [DNS et HTTPS](#6-dns-et-https)
7. [Vérifier](#7-vérifier)
8. [Détruire (fin de chaque session)](#8-détruire-fin-de-chaque-session)
9. [Travailler sans identifiants AWS](#9-travailler-sans-identifiants-aws)
10. [Dépannage](#10-dépannage)

---

## 0. Prérequis

**Outils** (sous Windows, toutes les commandes de ce document se lancent dans **Git Bash**) :

| Outil | Version | Vérification |
|---|---|---|
| Git | toute version récente | `git --version` |
| Terraform | ≥ 1.14 | `terraform version` |
| AWS CLI | v2 | `aws --version` |
| GitHub CLI | toute version récente, connectée (`gh auth login`) | `gh auth status` |
| OpenSSL | fourni avec Git Bash | `openssl version` |
| Session Manager plugin | facultatif, pour ouvrir un shell sur une instance | `session-manager-plugin --version` |

**Accès** :

- être collaborateur du dépôt avec le droit d'écriture ;
- pour les étapes 1, 2, 4, 6 à 8 : être le **référent AWS** (ou son suppléant), seul à avoir le Learner Lab qui porte l'infrastructure ;
- pour l'étape 6 : avoir accès à la zone DNS de `aero-nex.fr` chez le registrar.

```bash
git clone https://github.com/ebonnard91/projet-infrastructure-novasphere.git
cd projet-infrastructure-novasphere
```

Le module de l'équipe (pile web : Security Groups, Launch Template, ALB, target group, listeners, ASG, certificat ACM) est dans un dépôt séparé, [terraform-aws-web-stack](https://github.com/ebonnard91/terraform-aws-web-stack), appelé par tag (`?ref=v1.0.0`). `terraform init` le télécharge : rien à cloner.

## 1. Identifiants AWS du lab

1. AWS Academy → Learner Lab → **Start Lab**, attendre le voyant vert.
2. **AWS Details** → **AWS CLI : Show** → copier le bloc dans `~/.aws/credentials`, sous `[default]`.
3. Vérifier :

```bash
aws sts get-caller-identity   # doit afficher un ARN .../voclabs/...
aws configure set region us-east-1
```

Ces identifiants (clé, clé secrète, jeton de session) expirent au bout de **4 heures** et changent à chaque Start Lab.

## 2. Bucket du state (une fois par lab)

Le lab refuse la ressource Terraform `aws_s3_bucket` : le bucket se crée à la CLI. Il est versionné (retour à un state précédent), chiffré et fermé au public. Le verrouillage est natif (`use_lockfile = true` dans `backend.tf`) : aucune table DynamoDB.

```bash
BUCKET=novasphere-tfstate-miz

aws s3api create-bucket --bucket "$BUCKET" --region us-east-1
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# Contrôle
aws s3api get-bucket-versioning --bucket "$BUCKET"   # "Status": "Enabled"
```

> **Suppléant AWS** : un nom de bucket est unique dans tout AWS. Dans un autre lab, choisir un autre nom (par exemple `novasphere-tfstate-<trigramme>`) et le reporter dans `envs/dev/backend.tf` et `envs/prod/backend.tf` par une pull request.

## 3. Réglages du dépôt GitHub (une fois)

Dans le dépôt, **Settings** :

| Où | Réglage |
|---|---|
| Collaborators | les membres de l'équipe et l'intervenant, droit d'écriture ; personne d'autre (un collaborateur peut lire les secrets de la CI) |
| Branches → règle sur `main` | pull request obligatoire, 1 approbation, approbations annulées par un nouveau push, pas de force-push, règle appliquée aux administrateurs |
| Environments → `dev` | aucune règle |
| Environments → `prod` | **Required reviewers** : les autres membres de l'équipe |

Variable et secrets applicatifs (les mots de passe sont générés et envoyés directement à GitHub, sans jamais s'afficher) :

```bash
gh variable set OWNER --body miz                               # trigramme du référent AWS

openssl rand -base64 24 | tr -d '\n' | gh secret set DB_PASSWORD_DEV
openssl rand -base64 24 | tr -d '\n' | gh secret set DB_PASSWORD_PROD
```

Un secret par environnement : la prod ne lit jamais le secret de dev. Terraform l'écrit dans Parameter Store (`/novasphere/<env>/db_password`, `SecureString`) en écriture seule (`value_wo`) : la valeur n'est jamais dans le state.

## 4. Secrets de session de la CI (à chaque Start Lab)

La CI travaille dans le lab du référent AWS avec ses identifiants de session. Après chaque **Start Lab**, et juste avant la soutenance, les recopier dans les secrets du dépôt (après l'étape 1) :

```bash
aws configure get aws_access_key_id     | tr -d '\n' | gh secret set AWS_ACCESS_KEY_ID
aws configure get aws_secret_access_key | tr -d '\n' | gh secret set AWS_SECRET_ACCESS_KEY
aws configure get aws_session_token     | tr -d '\n' | gh secret set AWS_SESSION_TOKEN

gh secret list   # les trois secrets doivent avoir la date du jour
```

Les valeurs passent par un tube : elles n'apparaissent ni à l'écran ni dans l'historique du shell.

## 5. Déployer

Le déploiement se fait **uniquement par la CI**, jamais par un `terraform apply` local.

### Par une pull request (cas normal)

```bash
git switch main && git pull
git switch -c feature/ma-modification
# ... modification ...
terraform -chdir=envs/dev fmt && terraform -chdir=envs/prod fmt
git commit -am "feat: ma modification"
git push -u origin feature/ma-modification
gh pr create --base main --fill
```

1. Le workflow **terraform-pr** lance gitleaks, checkov, `fmt -check`, `validate`, puis poste le `plan` de dev et celui de prod en commentaire de la PR.
2. Un autre membre relit le plan et approuve la PR, puis elle est fusionnée.
3. Le workflow **terraform-apply** applique dev (`plan -out` puis `apply` du fichier de plan), puis attend l'approbation de prod : **Actions → terraform-apply → Review deployments → prod → Approve**.

Une fusion qui ne touche que la documentation ne déclenche aucun déploiement.

### Après un Start Lab (infrastructure détruite à la session précédente)

Après l'étape 4 : **Actions → terraform-apply → Run workflow** (branche `main`), puis approuver prod. Compter 5 à 10 minutes par environnement (plus au tout premier déploiement, voir étape 6).

## 6. DNS et HTTPS

Le DNS de `aero-nex.fr` est géré chez le registrar, hors AWS. Deux enregistrements par environnement :

| Enregistrement | Quand le créer | Valeur |
|---|---|---|
| CNAME de **validation ACM** | une seule fois par lab (il reste valable après un destroy) | lu dans ACM, voir ci-dessous |
| CNAME **applicatif** `dev` / `app` | après **chaque** redéploiement complet (le nom de l'ALB change) | `terraform output -raw alb_dns_name` |

**Premier déploiement dans un lab** : le job d'apply s'arrête sur `aws_acm_certificate_validation` (45 minutes au maximum) jusqu'à ce que le CNAME de validation existe. Pendant qu'il attend, le lire et le créer chez le registrar :

```bash
aws acm list-certificates --region us-east-1 --certificate-statuses PENDING_VALIDATION \
  --query "CertificateSummaryList[].[DomainName,CertificateArn]" --output text

aws acm describe-certificate --region us-east-1 --certificate-arn <ARN> \
  --query "Certificate.DomainValidationOptions[0].ResourceRecord"
```

Les déploiements suivants trouvent le CNAME déjà en place et le certificat est validé en quelques minutes.

**Après chaque déploiement** : le nom DNS de l'ALB est affiché dans le résumé du run (**Actions → run → Summary**) et par `terraform output` (étape 7). Mettre à jour le CNAME `dev.aero-nex.fr` ou `app.aero-nex.fr` vers ce nom.

## 7. Vérifier

Lire les sorties de l'environnement (identifiants de l'étape 1 nécessaires) :

```bash
cd envs/dev                      # ou envs/prod
terraform init
terraform output
ALB=$(terraform output -raw alb_dns_name)
ASG=novasphere-dev-web-asg       # ou novasphere-prod-web-asg
```

| Vérification | Commande | Résultat attendu |
|---|---|---|
| Page servie, contenu de l'environnement | `curl -s https://dev.aero-nex.fr` | `novasphere - dev` et `Secret applicatif : lu depuis Parameter Store` |
| Même chose sans attendre le DNS | `curl -sk https://$ALB` | idem (`-k` : le certificat ne couvre pas le nom AWS de l'ALB) |
| Redirection HTTP → HTTPS | `curl -sI http://$ALB` | `301` et `Location: https://...` |
| Deux instances saines | `aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG --query "AutoScalingGroups[0].Instances[].[InstanceId,AvailabilityZone,HealthStatus]" --output table` | 2 lignes `Healthy`, une par zone |
| Secret présent et chiffré, valeur non affichée | `aws ssm get-parameter --name /novasphere/dev/db_password --query "Parameter.[Name,Type,Version]"` | `SecureString` |
| Aucune dérive | **Actions → terraform-drift → Run workflow** | `Aucune dérive` pour dev et prod |

Ouvrir un shell sur une instance sans SSH (Session Manager plugin requis) :

```bash
aws ssm start-session --target <InstanceId>
```

Les contrôles d'absence de secret dans le state et dans l'historique Git sont dans [SECURITE.md, section 1.12](SECURITE.md).

## 8. Détruire (fin de chaque session)

Rien ne doit tourner entre deux sessions : un ALB oublié consomme le budget du lab.

### Par la CI (recommandé)

**Actions → terraform-destroy → Run workflow** :

- `environment` : `dev-et-prod` ;
- `confirmation` : `DESTROY`.

Approuver le job prod. Le workflow détruit prod puis dev, et refuse de se lancer si le dernier `terraform-apply` n'est pas terminé avec succès.

### En local (si la CI ne répond plus)

Sur le poste du référent AWS, avec les identifiants de l'étape 1. Les valeurs de chaque environnement viennent de `terraform.tfvars`, copié depuis le modèle et ignoré par Git :

```bash
read -rs -p "db_password (non utilisé par un destroy) : " TF_VAR_db_password; echo
export TF_VAR_db_password

for env in prod dev; do
  cp -n envs/$env/terraform.tfvars.example envs/$env/terraform.tfvars
  terraform -chdir=envs/$env init
  terraform -chdir=envs/$env destroy
done
```

### Contrôle

```bash
aws elbv2 describe-load-balancers --query "LoadBalancers[].LoadBalancerName"        # []
aws ec2 describe-instances --filters "Name=tag:Name,Values=novasphere-*-web" \
  Name=instance-state-name,Values=pending,running \
  --query "Reservations[].Instances[].InstanceId"                                  # []
```

Le bucket du state et les CNAME chez le registrar sont conservés : ils ne coûtent rien et resservent à la session suivante.

## 9. Travailler sans identifiants AWS

Les membres autres que le référent AWS n'ont besoin d'aucun identifiant : ils travaillent par branche et pull request (jamais par fork, qui ne reçoit pas les secrets), vérifient en local le format et la syntaxe, et lisent le plan dans la PR.

```bash
for env in dev prod; do
  terraform -chdir=envs/$env fmt -check -recursive
  terraform -chdir=envs/$env init -backend=false
  terraform -chdir=envs/$env validate
done
```

## 10. Dépannage

| Symptôme | Cause | Solution |
|---|---|---|
| `ExpiredToken` ou `InvalidClientTokenId` dans un run | identifiants de session expirés (4 h) ou lab redémarré | Start Lab, étapes 1 et 4, puis **Re-run jobs** |
| `Error acquiring the state lock` | un autre plan ou apply tient le verrou | attendre la fin de l'autre run ; si un run a été tué, `terraform force-unlock <ID>` depuis le poste du référent |
| apply bloqué ou en échec sur `aws_acm_certificate_validation` | CNAME de validation absent ou faux | étape 6 |
| `curl` sur `dev.aero-nex.fr` vers un ancien ALB ou sans réponse | CNAME applicatif non mis à jour, ou propagation DNS | étape 6 ; en attendant, `curl -sk https://$ALB` |
| job `apply prod` en attente | approbation requise sur l'environnement `prod` | un relecteur approuve dans **Review deployments** |
| page avec `Secret applicatif : ERREUR` | paramètre absent au démarrage de l'instance, ou instance sans `LabInstanceProfile` | vérifier `aws ssm get-parameter --name /novasphere/<env>/db_password --query Parameter.Name`, puis remplacer les instances (le script de démarrage ne tourne qu'au lancement) : `aws autoscaling start-instance-refresh --auto-scaling-group-name $ASG` |
| `NoSuchBucket` au `terraform init` | bucket du state absent dans ce lab | étape 2 |
| erreur sur `db_password` ou `aws_ssm_parameter` dans un run | secret `DB_PASSWORD_DEV` ou `DB_PASSWORD_PROD` manquant | étape 3 |
