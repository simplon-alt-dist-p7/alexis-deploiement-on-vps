#!/usr/bin/env bash
# Déploie l'API sur la VM : mise à jour depuis main, reconstruction,
# relance des conteneurs, puis vérification que l'API répond.

# Tout le code est dans main(), appelée sur la dernière ligne : bash lit le
# script en entier avant de l'exécuter, même si le git pull le modifie.
main() {
  # Arrêt à la première erreur, sur une variable non définie,
  # ou si une commande échoue au milieu d'un |
  set -euo pipefail

  # Se placer dans le dossier du script, d'où qu'on le lance
  cd "$(dirname "$0")"

  if [ ! -f .env ]; then
    echo "ERREUR : fichier .env absent dans $(pwd). Copier .env.example vers .env et le remplir." >&2
    exit 1
  fi

  # Mise à jour depuis main, sans écraser de modifications faites sur le serveur
  if [ "$(git branch --show-current)" != "main" ]; then
    echo "ERREUR : le dépôt n'est pas sur la branche main." >&2
    exit 1
  fi
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "ERREUR : fichiers modifiés sur le serveur, déploiement annulé :" >&2
    git status --short --untracked-files=no >&2
    exit 1
  fi
  git pull --ff-only origin main

  # Construction d'abord : si elle échoue, les conteneurs en place continuent de tourner.
  # Docker Compose ne touche qu'aux conteneurs de ce projet.
  docker compose build
  docker compose up -d

  # default.conf est monté dans nginx : Docker ne voit pas qu'il a changé,
  # le conteneur est donc recréé pour relire le fichier
  docker compose up -d --force-recreate --no-deps nginx

  # Vérification : l'API doit répondre dans la minute
  for tentative in $(seq 1 30); do
    if curl -fs http://127.0.0.1:7700/auth > /dev/null; then
      # Suppression des images inutilisées (les volumes, donc la base, ne sont pas touchés)
      docker image prune -f
      echo "Déploiement terminé : l'API répond."
      exit 0
    fi
    echo "En attente de l'API ($tentative/30)..."
    sleep 2
  done

  echo "ERREUR : l'API ne répond pas après le déploiement." >&2
  docker compose ps >&2
  docker compose logs --tail 50 api nginx >&2
  exit 1
}

main "$@"; exit
