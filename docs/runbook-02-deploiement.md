# Runbook phase 2 : déploiement manuel de l'API

## Tâches effectuées

### 1. État des lieux de la VM

- `docker --version` : Docker absent.
- `git --version` : Git 2.43.0 présent.
- `free -h` : 1,9 Go de mémoire, pas de swap.
- `nginx -v` : Nginx absent.

### 2. Installation de Docker

- Ajout du dépôt officiel de Docker (clé GPG et fichier `/etc/apt/sources.list.d/docker.sources`), en suivant https://docs.docker.com/engine/install/ubuntu/.
- `sudo apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin` : Docker 29.10.2 et Compose 5.8.1.
- `sudo docker run hello-world` affiche `Hello from Docker!`.
- Utilisation sans `sudo` : `sudo usermod -aG docker $USER`, puis reconnexion. `docker run hello-world` fonctionne sans `sudo`. Le groupe `docker` donne un accès équivalent à root (voir runbook 1).

### 3. Récupération du code

```bash
mkdir -p ~/apps && cd ~/apps
git clone https://github.com/simplon-alt-dist-p7/alexis-deploiement-on-vps.git
cd alexis-deploiement-on-vps
```

### 4. Fichier `.env`

- `cp .env.example .env`, puis `chmod 600 .env` : seul mon compte peut le lire.
- Valeurs générées avec `openssl rand -hex 32` pour `JWT_SECRET`, et `openssl rand -hex 24` pour `DB_PASSWORD`, `SEED_ADMIN_PASSWORD` et `SEED_USER_PASSWORD`, puis saisies avec `nano .env`.

### 5. Lancement des conteneurs

- `docker compose up -d --build` : image de l'API construite en 17 secondes, sans besoin de swap.
- `docker compose ps` : les 4 conteneurs tournent. Seuls `nginx` (`127.0.0.1:7700`) et `adminer` (`127.0.0.1:8080`) publient un port, et uniquement sur la VM.
- Depuis la VM : `curl -i http://127.0.0.1:7700/auth` répond `200` (`Health check successful`), et `curl -s http://127.0.0.1:7700/categories` renvoie les 4 catégories.

### 6. Nginx sur la VM

- Nginx n'était pas installé : `sudo apt install nginx` (version 1.24.0).
- Depuis mon Mac, `curl -I http://<ip>:<port_http>` affiche la page par défaut de Nginx : l'URL HTTP fournie mène bien au port 80 de la VM.
- Sauvegarde de `/etc/nginx/sites-available/default`, puis modification du bloc `server` :

```nginx
        server_name _;
        server_tokens off;

        location / {
                proxy_pass http://127.0.0.1:7700;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
        }
```

`server_tokens off` : la réponse n'affiche plus la version de Nginx, seulement `Server: nginx`.

- `sudo nginx -t && sudo systemctl reload nginx`.

### 7. Vérifications depuis Internet

- `curl` depuis mon Mac : `/auth` répond `200`, `/categories` renvoie les 4 catégories, `/books` répond `401` sans jeton.
- Navigateur : `http://<ip>:<port_http>/categories` affiche les catégories.
- Postman : `POST /auth/login` avec `user@example.com` renvoie un jeton (`isAdmin: false`), puis `GET /books` avec ce jeton renvoie les 7 livres et leur catégorie.
- Adminer, par un tunnel SSH : `ssh -L 8080:127.0.0.1:8080 vm22`, puis `http://localhost:8080` (PostgreSQL, serveur `db`, utilisateur `postgres`, base `app`). Les tables `books`, `categories`, `migrations` et `users` sont présentes.

## Constats

- L'API est accessible en HTTP sur `http://<ip>:<port_http>`. HTTPS n'est pas en place : l'IP est partagée par la promo, et l'infra ne fournit qu'une URL en `http` avec un port. Impossible d'obtenir seul un certificat dans ces conditions. À voir avec l'équipe pédagogique.
- Aucun service de `docker-compose.yml` n'a de politique `restart:` : après un redémarrage de la VM, il faut relancer `docker compose up -d`.

## Questions de compréhension

**1. Pourquoi le port `7700` est-il publié sur `127.0.0.1` et pas sur `0.0.0.0` ?**
`127.0.0.1` est l'adresse de la machine elle-même : le port n'est joignable que depuis la VM. De l'extérieur, on passe forcément par le Nginx de la VM. Avec `0.0.0.0`, l'API serait joignable directement depuis l'extérieur, sans Nginx, et Docker ouvrirait le port même avec un pare-feu actif.

**2. Où sont stockées les données de PostgreSQL ? Que se passe-t-il avec `docker compose down -v` ?**
Dans le volume Docker `pgdata`, sur le disque de la VM, et pas dans le conteneur : elles survivent à sa suppression. `down` supprime les conteneurs mais garde les volumes. `down -v` supprime aussi les volumes, donc toute la base. Au démarrage suivant, la base repart vide et seul le seed la remplit.

**3. Le seed recrée-t-il les utilisateurs au redémarrage de `api` ?**
Non. Le seed tourne à chaque démarrage, mais il vérifie d'abord si chaque utilisateur, catégorie ou livre existe (`existsBy`) et ne crée que ce qui manque. Changer un mot de passe du seed dans `.env` ne modifie donc pas un compte déjà créé.

**4. Pourquoi des migrations plutôt que `synchronize: true` en production ?**
Les migrations gèrent la structure des tables avec des scripts versionnés dans Git, relus et appliqués une seule fois. La table `migrations` garde la trace de celles déjà jouées. `synchronize: true` modifie les tables automatiquement à chaque démarrage, et un simple renommage peut supprimer une colonne et ses données sans prévenir.

**5. Pourquoi `.env` n'est-il pas dans Git ? Comment l'application le reçoit-elle ?**
Il contient les secrets, et le dépôt est public : un secret commité reste pour toujours dans l'historique. Le fichier est créé à la main sur le serveur, à partir de `.env.example`. Docker Compose le lit, remplace les variables de `docker-compose.yml` et les transmet au conteneur, où l'application les lit avec `process.env`. `.dockerignore` l'exclut aussi de l'image.
