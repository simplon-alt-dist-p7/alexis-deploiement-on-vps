# Runbook phase 1 : prise en main et sécurisation de la VM

## Tâches effectuées

### 1. Première connexion

- Connexion avec le mot de passe fourni : `ssh -o PubkeyAuthentication=no -p <port> ubuntu@<ip>`. L'option évite de proposer mes autres clés SSH au serveur.
- Empreinte du serveur acceptée, puis vérifiée sur la VM avec `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` : identique (`SHA256:/Fwer4/…`).
- `hostname` affiche `vm-22`, conforme au tableau fourni.

### 2. Changement du mot de passe

- `passwd`, avec un mot de passe généré et stocké dans mon gestionnaire de mots de passe. Reconnexion testée dans un second terminal avant de fermer la session.
- Fait avant la mise à jour : le mot de passe initial était partagé dans un tableau, et `sudo` ne demande pas de mot de passe sur cette VM.

### 3. Mise à jour du système

- `sudo apt update` puis `sudo apt upgrade` : 21 paquets mis à jour, dont 8 correctifs de sécurité.
- Redémarrage (`sudo reboot`), car un nouveau noyau attendait (`System restart required`).
- Vérifié après le redémarrage : `uname -r` affiche `6.8.0-155-generic`, et `/var/run/reboot-required` n'existe plus.

### 4. Clé SSH

- Création sur mon Mac : `ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_vm22 -C "mac-alexis vm-22"`. Nom dédié pour ne pas écraser ma clé existante, passphrase différente du mot de passe de la VM.
- Vérifié que la clé est protégée : `ssh-keygen -y -P "" -f ~/.ssh/id_ed25519_vm22` répond `incorrect passphrase`.
- Copie sur la VM : `ssh-copy-id -i ~/.ssh/id_ed25519_vm22.pub -p <port> ubuntu@<ip>`. Le `-i` évite de copier mes autres clés. `~/.ssh/authorized_keys` ne contient que cette clé.
- Test : connexion avec la passphrase de la clé, sans mot de passe. `/var/log/auth.log` affiche `Accepted publickey … SHA256:V+Q7RKj…`, l'empreinte de ma clé.
- Raccourci dans `~/.ssh/config` sur mon Mac, pour me connecter avec `ssh vm22` :

```
Host vm22
    HostName <ip>
    Port <port>
    User ubuntu
    IdentityFile ~/.ssh/id_ed25519_vm22
    IdentitiesOnly yes
    AddKeysToAgent yes
    UseKeychain yes
    ForwardAgent no
```

`IdentitiesOnly` : seule cette clé est proposée. `UseKeychain` : la passphrase est gardée par le trousseau macOS. `ForwardAgent no` : le serveur ne peut pas utiliser mes clés.

### 5. Désactivation de la connexion par mot de passe

- Vérifié qu'aucun fichier de `/etc/ssh/sshd_config.d/` n'impose ce réglage : le dossier est vide.
- Sauvegarde de `/etc/ssh/sshd_config`, puis ligne 66 passée à `PasswordAuthentication no`.
- `sudo sshd -T` affiche `passwordauthentication no`, puis `sudo sshd -t && sudo systemctl restart ssh`.
- Tests depuis un nouveau terminal, avec une session de secours ouverte :
  - `ssh vm22` : connexion OK ;
  - `ssh -o PubkeyAuthentication=no -p <port> ubuntu@<ip>` : `Permission denied (publickey).`

### 6. fail2ban

- Vérifié d'abord que la VM voit ma vraie IP et pas celle du serveur Proxmox (`echo $SSH_CONNECTION`), pour ne pas risquer de bannir le serveur.
- `sudo apt install fail2ban` : protection SSH active dès l'installation (bannissement de 10 minutes par défaut).
- Fichier `/etc/fail2ban/jail.local` (5 échecs en 10 minutes : bannissement d'1 heure) :

```
[sshd]
enabled = true
maxretry = 5
findtime = 10m
bantime = 1h
```

- `sudo fail2ban-client -t && sudo systemctl restart fail2ban`, puis vérifié : `sudo fail2ban-client get sshd bantime` affiche `3600`, et `sudo fail2ban-client status sshd` montre le jail actif.

## Constats

- 661 tentatives de connexion par mot de passe échouées entre le 10 et le 16 décembre, avant l'étape 5, dont 9 sur le compte `ubuntu`. Les comptes les plus essayés : `admin`, `user`, et des comptes par défaut de box ou d'équipements réseau. Un port SSH non standard ne suffit pas à arrêter les robots.
- Aucune connexion inconnue dans l'historique (`last -i`, `/var/log/auth.log`).
- `sudo -l` : le compte `ubuntu` a une règle `NOPASSWD`, ajoutée à la création de la VM. Je l'ai gardée : l'ajout au groupe `docker` en phase 2 donnera de toute façon un accès équivalent à root.
- fail2ban au bout de 24 heures : à compléter.
