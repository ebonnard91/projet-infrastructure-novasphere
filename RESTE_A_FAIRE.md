# Reste-à-faire (séance 9)

Fiche nominative du Groupe 2 (5SRC 2), écrite en fin de séance 9, puis tenue à jour jusqu'au tag `rendu-final`. Chaque item a **un responsable** : la contribution de chacun est lue dans l'historique Git et dans cette fiche.

Règles détaillées (commits, relecture, secrets) : [CONTRIBUTING.md](CONTRIBUTING.md).

---
## PRES PROJET
## 1. Méthode de fonctionnement

### 1.1 Point d'équipe : répartir les tâches

Au début de chaque session de travail, l'équipe fait un point court :

1. relire la liste des items (section 2) et l'état de ceux en cours ;
2. ajouter les nouveaux items repérés (revue, CI en échec, retour de l'intervenant) ;
3. attribuer chaque item libre à **un seul responsable** et désigner **un relecteur**, qui sera un autre membre ;
4. fixer le nom de la branche de chaque item (section 1.2) ;
5. noter l'échéance.

Le référent Git reporte les décisions dans ce fichier, dans une PR `docs/reste-a-faire-<date>`.

### 1.2 Une branche par item, à partir de `dev`

Chaque responsable crée sa branche depuis `dev` à jour, sur son poste et sous son propre nom :

```bash
git switch dev
git pull origin dev
git switch -c <préfixe>/<sujet>
```

| Préfixe | Usage | Exemple |
|---|---|---|
| `feature/` | nouvelle ressource, nouveau script, nouveau workflow | `feature/ci-secrets` |
| `fix/` | correction de code, de CI ou d'un résultat de scan | `fix/asg-min-size` |
| `docs/` | documentation seule | `docs/securite-iam` |

Une branche traite un seul item. Si un item en révèle un autre, on l'ajoute à la liste au point suivant, au lieu de l'ajouter à la branche en cours.

### 1.3 Du travail fini au déploiement

```text
<préfixe>/<sujet> ──PR──► dev ──PR──► main ──► terraform-apply (dev, puis prod après approbation)
     │                     │
     │                     └─ relecture d'un autre membre, plan lu en commentaire
     └─ fmt + validate en local avant chaque push
```

1. Le responsable pousse sa branche et ouvre une PR vers `dev`, en citant le numéro de l'item.
2. Le relecteur désigné relit le code et le plan posté par la CI, puis approuve.
3. Le responsable fusionne la PR et coche l'item dans ce fichier, dans la même PR ou dans la suivante.
4. Quand `dev` est stable, le référent Git ouvre la PR `dev → main`. Le merge déclenche le déploiement.

---

## 2. Items

Gravité : **C** critique (plafonne une composante), **É** élevée (point du socle manquant), **M** moyenne, **F** faible.

| # | Item | Branche | Grav. | Responsable | Relecteur | Échéance | Fait |
|---|---|---|---|---|---|---|---|
| 1 | Faire passer dans `main` le `.gitignore` et le retrait de `.terraform/`, déjà fusionnés dans `dev` (PR `dev → main`) | — | C | | | | ☐ |
| 2 | Relire et fusionner : dev et prod avec un code identique, `vpc_id` en sortie | `fix/alignement-envs` | É | | | | ☐ |
| 3 | Relire et fusionner : README de déploiement de zéro | `docs/readme` | C | | | | ☐ |
| 4 | Relire et fusionner : correction de `CADRAGE.md` (module, extension HTTPS) | `docs/cadrage-correction` | M | | | | ☐ |
| 5 | Faire revalider la fiche de cadrage par l'intervenant (certificat ACM validé par DNS au lieu d'un certificat autosigné) | — | M | | | | ☐ |
| 6 | Script `scripts/ci-secrets.sh` : identifiants du lab vers les secrets du dépôt, à chaque Start Lab | `feature/ci-secrets` | É | | | | ☐ |
| 7 | `ci_oidc_compte_classique.tf.exemple` dans `envs/dev` et `envs/prod` (fournisseur OIDC et rôle CI, non appliqué) ; supprimer les `ci.tf` vides | `feature/oidc-exemple` | É | | | | ☐ |
| 8 | `SECURITE.md` : politique IAM idéale de l'instance et comparaison avec `LabInstanceProfile` ; créer `iam_compte_classique.tf.exemple`, cité dans `secrets.tf` | `docs/securite-iam` | É | | | | ☐ |
| 9 | `SECURITE.md` : tableau des résultats gitleaks | `docs/securite-gitleaks` | M | | | | ☐ |
| 10 | ASG avec un minimum de 2 instances : `min_size = 2`, nouveau tag du module `v1.1.0`, puis `ref=v1.1.0` dans les deux environnements | `fix/asg-min-size` | É | | | | ☐ |
| 11 | Supprimer les fichiers vides : `envs/*/bootstrap.sh`, `templates/.gitkeep` | `fix/nettoyage-envs` | F | | | | ☐ |
| 12 | Suivre le README de zéro dans un lab vierge (membre qui n'a pas écrit le README), et corriger les écarts | `docs/readme-retours` | C | | | | ☐ |
| 13 | Vérifier un `plan` vide sur dev et prod après le dernier merge (workflow `terraform-drift`) | — | É | | | | ☐ |
| 14 | Préparer la PR de démonstration, avec un changement visible sur la page | `feature/demo-soutenance` | É | | | | ☐ |
| 15 | Répétition de la démonstration : chaque membre pilote sa partie et sait expliquer le plan B | — | É | | | | ☐ |
| 16 | Poser le tag `rendu-final` sur `main` avant la date de gel | — | C | | | | ☐ |

---

## 3. Signatures

Fiche établie en fin de séance 9, le 29/11/2026.

| Membre | Rôle | Signature |
|---|---|---|
| Esteban Bonnard | Référent Git | |
| Benjamin Leberre | Suppléant Git | |
| Massimo Izzi | Référent AWS | |
| Quentin Gouby-Ollivier | Suppléant AWS | |
