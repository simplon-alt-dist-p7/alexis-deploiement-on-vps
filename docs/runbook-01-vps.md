# Runbook phase 1 : prise en main et sécurisation de la VM

## Tâches effectuées

### 1. Première connexion

- Connexion avec le mot de passe fourni : `ssh -o PubkeyAuthentication=no -p <port> ubuntu@<ip>`.
- Empreinte du serveur acceptée.
- `hostname` affiche `vm-22`, conforme au tableau fourni.

### 2. Changement du mot de passe

- `passwd`, avec un mot de passe généré et stocké dans mon gestionnaire de mots de passe. Reconnexion testée dans un second terminal avant de fermer la session.

### 3. Mise à jour du système

- `sudo apt update` puis `sudo apt upgrade` : 21 paquets mis à jour, dont 8 correctifs de sécurité.
- Redémarrage (`sudo reboot`), car un nouveau noyau attendait (`System restart required`).

### 4. Clé SSH

- Création sur mon Mac : `ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_vm22 -C "mac-alexis vm-22"`. Nom dédié pour ne pas écraser ma clé existante, passphrase différente du mot de passe de la VM.
- Copie sur la VM : `ssh-copy-id -i ~/.ssh/id_ed25519_vm22.pub -p <port> ubuntu@<ip>`.
- Test : connexion avec la passphrase de la clé, sans mot de passe.
- Raccourci dans `~/.ssh/config` sur mon Mac, pour me connecter avec `ssh vm22` :

```
Host vm22
    HostName <ip>
    Port <port>
    User ubuntu
    IdentityFile ~/.ssh/id_ed25519_vm22
    IdentitiesOnly yes
```

### 5. Désactivation de la connexion par mot de passe

- Sauvegarde de `/etc/ssh/sshd_config`, puis `PasswordAuthentication` passé à `no`.
- `sudo sshd -T` affiche `passwordauthentication no`, puis `sudo sshd -t && sudo systemctl restart ssh`.
- Tests depuis un nouveau terminal, avec une session de secours ouverte :
  - `ssh vm22` : connexion OK ;
  - `ssh -o PubkeyAuthentication=no -p <port> ubuntu@<ip>` : `Permission denied (publickey).`

### 6. fail2ban

- Vérifié d'abord que la VM voit ma vraie IP et pas celle du serveur Proxmox (`echo $SSH_CONNECTION`), pour ne pas risquer de bannir le serveur.
- `sudo apt install fail2ban`.
- Fichier `/etc/fail2ban/jail.local` :

```
[sshd]
enabled = true
maxretry = 5
findtime = 10m
bantime = 1h
```

- `sudo fail2ban-client -t && sudo systemctl restart fail2ban`, puis `sudo fail2ban-client status sshd` : jail `sshd` actif.

## Constats

- 661 tentatives de connexion par mot de passe échouées entre le 10 et le 16 décembre, avant l'étape 5 : un port SSH non standard n'arrête pas les robots.
- `sudo -l` : le compte `ubuntu` a une règle `NOPASSWD`, ajoutée à la création de la VM. Je l'ai gardée : l'ajout au groupe `docker` en phase 2 donnera de toute façon un accès équivalent à root.
- fail2ban après 30 heures (`sudo fail2ban-client status sshd`) : 103 échecs comptés, aucune IP bannie.
