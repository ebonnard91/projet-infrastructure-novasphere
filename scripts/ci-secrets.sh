#!/usr/bin/env bash
# Recopie les identifiants de session du Learner Lab du referent AWS dans les
# secrets du depot GitHub, pour que la CI (plan, apply, drift, destroy) travaille
# dans ce lab. A lancer apres chaque Start Lab, et juste avant la soutenance.
#
# Prerequis :
#   - identifiants du lab copies dans ~/.aws/credentials (AWS Details > AWS CLI : Show)
#   - gh connecte (gh auth login) avec le droit d'ecriture sur le depot
#
# Usage :
#   scripts/ci-secrets.sh                      # profil "default", depot courant
#   AWS_PROFILE=lab scripts/ci-secrets.sh      # autre profil
#   REPO=owner/depot scripts/ci-secrets.sh     # autre depot
#
# Aucune valeur n'est affichee : elles passent de aws a gh par un tube.
set -euo pipefail

PROFILE="${AWS_PROFILE:-default}"

for cmd in aws gh; do
  command -v "$cmd" >/dev/null || { echo "erreur : $cmd introuvable" >&2; exit 1; }
done

gh auth status >/dev/null 2>&1 || { echo "erreur : gh non connecte (gh auth login)" >&2; exit 1; }
REPO="${REPO:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"

# Les identifiants doivent etre valides avant d'etre publies : un jeton expire
# ferait echouer la CI plus tard, avec un message moins clair.
if ! IDENTITY=$(aws sts get-caller-identity --profile "$PROFILE" --query Arn --output text 2>/dev/null); then
  echo "erreur : identifiants du profil '$PROFILE' invalides ou expires (Start Lab, puis recopier AWS Details)" >&2
  exit 1
fi
echo "Lab : $IDENTITY"
echo "Depot : $REPO"

# nom de la cle dans ~/.aws/credentials -> nom du secret GitHub
publish() {
  local key="$1" secret="$2" value
  value=$(aws configure get "$key" --profile "$PROFILE" | tr -d '\r\n')
  if [ -z "$value" ]; then
    echo "erreur : $key absent du profil '$PROFILE'" >&2
    exit 1
  fi
  printf '%s' "$value" | gh secret set "$secret" --repo "$REPO"
  unset value
}

publish aws_access_key_id     AWS_ACCESS_KEY_ID
publish aws_secret_access_key AWS_SECRET_ACCESS_KEY
publish aws_session_token     AWS_SESSION_TOKEN

echo
echo "Secrets mis a jour (valables 4 h) :"
gh secret list --repo "$REPO" | grep -E '^AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)\b'
