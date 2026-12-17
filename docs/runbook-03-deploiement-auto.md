# Runbook phase 3 : déploiement automatique

## Tâches effectuées

### 1. Script `deploy.sh`

Créé à la racine du dépôt et rendu exécutable avant le commit : git enregistre ce droit, rien à faire sur la VM. Ce que fait le script :

1. S'arrête à la première erreur (`set -euo pipefail`).
2. Se place dans son propre dossier, d'où qu'on le lance.
3. S'arrête avec un message si `.env` manque.
4. Refuse de continuer si des fichiers ont été modifiés sur la VM, puis lance `git pull --ff-only origin main`.
5. Lance `docker compose build`, puis `docker compose up -d` : si la construction échoue, les conteneurs en place ne sont pas touchés.
6. Recrée le conteneur `nginx` pour qu'il relise `default.conf`.
7. Vérifie que `/auth` répond (30 essais). Sinon, affiche l'état des conteneurs et les logs, et sort en erreur.
8. Supprime les images inutilisées (`docker image prune -f`), sans toucher aux volumes.

Tout le code est dans une fonction appelée sur la dernière ligne : bash lit le script en entier avant de l'exécuter, même si le `git pull` le modifie. Aucun `down -v` : la base est conservée.

Testé deux fois de suite sur la VM : résultat identique.

### 2. Clé de déploiement

La VM refuse les mots de passe (runbook 1) : GitHub Actions se connecte avec une clé dédiée.

- `ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_deploy_vm22 -C "github-actions deploy vm-22" -N ""` : sans passphrase, puisque GitHub Actions ne peut pas en taper.
- Clé publique ajoutée à `~/.ssh/authorized_keys` sur la VM, connexion testée avec cette seule clé.
- Clé privée enregistrée dans le secret `SSH_KEY`.

### 3. Secrets GitHub

Créés avec `gh secret set` (*Settings → Secrets and variables → Actions*) :

| Secret | Contenu |
| --- | --- |
| `SSH_HOST` | IP de la VM |
| `SSH_PORT` | port SSH |
| `SSH_USER` | `ubuntu` |
| `SSH_KEY` | clé privée de déploiement |
| `APP_DIR` | `/home/ubuntu/apps/alexis-deploiement-on-vps` |

### 4. Workflow `.github/workflows/deploy.yml`

- Déclenché par un push sur `main`, ou à la main (`workflow_dispatch`).
- `appleboy/ssh-action` figée en v1.2.5 par l'empreinte de son commit : `@master` peut changer à tout moment.
- Lance `cd $APP_DIR && ./deploy.sh` sur la VM. Le job passe au rouge si le script échoue.
- `concurrency` : un second déploiement attend la fin du premier.

`deploy.sh` a été fusionné dans `main` et récupéré sur la VM (`git pull`) avant le workflow, pour que le premier déploiement automatique trouve le script.

### 5. Validation

| Commit poussé sur `main` | Résultat |
| --- | --- |
| Ajout du workflow | déploiement vert |
| Ajout d'un livre au seed | déploiement vert, 8 livres en ligne (`GET /books`) |
| Faute volontaire dans le `Dockerfile` (`npm run biuld`) | job rouge, l'API répond toujours (`/auth` en `200`) |
| `git revert` de la faute | déploiement vert |
