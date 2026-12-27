# Laboratoire C-RAN et 5G Standalone

> Dans ce dépôt combiné, le guide canonique est [`../README.md`](../README.md). Les commandes ci-dessous sont lancées depuis la racine `cran-5g/`.

Ce dépôt de travail réunit deux démonstrations indépendantes : un C-RAN pédagogique RU–DU–CU en HTTP et un mini-réseau 5G Standalone avec UERANSIM et Open5GS. Un collecteur hôte, `mini-5g/visualization/observer.py`, observe les conteneurs des deux environnements pour les afficher dans le dashboard ; il ne relie pas leurs plans de données.

> **Important :** ce laboratoire ne représente pas une station radio réelle. Le C-RAN n’implémente pas F1/NG, et UERANSIM simule le gNB et les UE. Les messages HTTP, les compteurs d’interface et les débits de conteneurs ne sont ni des KPI radio ni une preuve d’une chaîne RU–DU–CU–Open5GS intégrée.

## But et périmètre

| Partie | Racine Terraform principale | Fonction |
|---|---|---|
| C-RAN d’origine | `cran-iac/` | Conteneurs Python RU, DU et CU échangeant des messages HTTP ; Prometheus, cAdvisor et Grafana. |
| 5G SA | `mini-5g/fiveg/terraform/` | Open5GS, MongoDB, UERANSIM (gNB et 1 à 5 UE), Data Network N6 et supervision. Trois UE sont configurés par défaut. |
| Observation commune | `mini-5g/visualization/observer.py` et `mini-5g/fiveg/docker/dashboard/` | Inventaire d’états Docker `cran-*` et `mini5g-*`, rendu des vues C-RAN et 5G SA, mesures locales UE et actions autorisées limitées aux conteneurs Mini-5G. |

La source Mini-5G contenait aussi `cran-simulation/`, seconde racine Terraform C-RAN réutilisant les noms Docker et réseaux `cran-*`. Elle a été retirée de cette copie publique pour éviter le doublon avec `cran-iac/`, qui est la racine C-RAN conservée. Le répertoire `mini-5g/integration/` contient un relais expérimental facultatif, non requis au démarrage normal.

## Architecture

```mermaid
flowchart LR
  subgraph CRAN["C-RAN pédagogique — racine cran-iac"]
    RU["RU Python"] -->|"HTTP POST :8080"| DU["DU Python"]
    DU -->|"HTTP POST :8080"| CU["CU Python"]
    CM["Prometheus / cAdvisor / Grafana"] -. "métriques conteneurs" .-> CU
  end

  subgraph SA["Mini-réseau 5G SA — racine mini-5g/fiveg/terraform"]
    UE["UE UERANSIM"] -->|"RLS simulé"| GNB["gNB UERANSIM"]
    GNB -->|"N2 : NGAP / SCTP 38412"| AMF["Open5GS AMF"]
    GNB -->|"N3 : GTP-U / UDP 2152"| UPF["Open5GS UPF"]
    AMF -->|"N11 / SBI HTTP/2"| SMF["Open5GS SMF"]
    SMF -->|"N4 : PFCP / UDP 8805"| UPF
    UPF -->|"N6"| DN["Data Network 172.30.12.10"]
    CORE["Autres fonctions Open5GS et MongoDB"] --- AMF
  end

  OBS["Observer hôte\nDocker API/CLI + runtime/state.json"] -. "lecture des états et journaux" .-> CRAN
  OBS -. "lecture des états, TUN et journaux" .-> SA
  OBS -->|"fichier runtime partagé / API locale"| DASH["Dashboard :8088\nmode C-RAN / mode 5G SA"]

  classDef observe stroke-dasharray: 5 5;
```

Les pointillés indiquent **l’observation**, pas un lien de données. Le chemin C-RAN HTTP reste séparé des réseaux Mini-5G : il n’y a pas d’interface F1, N2 ou N3 entre le CU pédagogique et Open5GS. Le dashboard peut montrer un seul environnement démarré ; les conteneurs de l’autre restent absents ou arrêtés dans l’inventaire.

## Prérequis et versions

- Hôte Linux avec accès au daemon Docker Linux (Ubuntu 24.04 en VM ou Ubuntu sous WSL2 avec Docker Desktop). Le compte doit pouvoir utiliser Docker sans commandes `sudo` dans les exemples.
- Docker Engine/Desktop et les commandes `docker`, `terraform`, `python3`, `bash`, `ip`, `ss`, `curl` ; accès réseau requis au premier `terraform init` et aux téléchargements/builds d’images.
- Docker doit pouvoir utiliser SCTP, `/dev/net/tun` et `CAP_NET_ADMIN`. Le préflight du projet les teste dans des conteneurs temporaires ; si ces tests échouent sous WSL2, utilise une VM Linux plutôt que de modifier l’hôte à l’aveugle.
- Terraform de référence testé : `1.9.8`. `cran-iac/` requiert Terraform `>= 1.5` et le provider `kreuzwerker/docker` `~> 3.0`; Mini-5G requiert Terraform `>= 1.5, < 2.0` et le provider Docker `4.2.0` (lockfile dans `mini-5g/fiveg/terraform/.terraform.lock.hcl`).
- Versions fixées par les définitions de build Mini-5G : Ubuntu `24.04`, Open5GS `v2.7.6`, UERANSIM `v3.2.8`, Node.js WebUI `22.14.0`, MongoDB `7.0.16`, Prometheus `2.53.0`, Grafana `11.1.0` et cAdvisor `0.54.1`. Le C-RAN d’origine utilise l’image Python `3.12-alpine` et cAdvisor `v0.49.1`.
- Prévoir plusieurs Go libres pour construire Open5GS/UERANSIM et stocker les images. Le préflight historique a été exécuté avec 4 CPU, environ 8,3 Gio de RAM, Docker Linux `29.1.3` et Terraform `1.9.8`; ces chiffres décrivent l’environnement testé, pas une garantie de performance.
- Pour les tests Python : `PyYAML` est nécessaire au contrôle statique ; le test API utilise les dépendances de `mini-5g/fiveg/docker/dashboard/requirements.txt` (FastAPI, Uvicorn, WebSockets et dépendances associées). Node.js local n’est pas nécessaire au fonctionnement du lab, mais sert au contrôle syntaxique du seed JS.

## Démarrage pas à pas

Exécute les commandes depuis la racine de ce dépôt. Les commandes `plan` sont des prévisualisations ; examine toujours les créations, mises à jour et destructions avant d’autoriser un `apply`. Ne réutilise jamais l’état Terraform d’une racine pour une autre.

### 1. Préflight

```bash
bash mini-5g/fiveg/scripts/preflight.sh
```

Le script vérifie les outils, l’OS du daemon Docker, les routes et les ports en écoute. Il télécharge `python:3.12.9-slim`, crée un réseau et des conteneurs de test temporaires aux noms uniques, valide SCTP inter-conteneurs, TUN avec `NET_ADMIN` et bind UDP/2152, puis nettoie ces seules ressources temporaires à la sortie. Il ne lance pas `sudo` et n’applique pas Terraform. Vérifie également qu’aucun service ne monopolise les ports du tableau ci-dessous.

### 2. C-RAN (environnement indépendant)

Vérifie d’abord si les conteneurs `cran-*` existent déjà et quelle racine Terraform en est propriétaire. Si le lab est déjà déployé, ne lance pas une deuxième racine sur ces noms.

```bash
terraform -chdir=cran-iac init
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac validate
terraform -chdir=cran-iac plan -var='ru_count=3'
```

Après examen du plan et confirmation que `cran-iac/` est bien le propriétaire des ressources, lance interactivement :

```bash
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=3'
```

Vérifie les processus et les messages reçus au CU :

```bash
docker ps -a --filter 'name=^/cran-'
docker logs --tail 20 cran-cu
```

Résultat attendu : `cran-ru-1` à `cran-ru-3`, `cran-du` et `cran-cu` actifs ; les journaux RU/DU/CU montrent les messages périodiques transportés en HTTP. Ce contrôle de santé ne prouve pas une interface radio ou 5G standard.

### 3. Mini-réseau 5G SA

```bash
terraform -chdir=mini-5g/fiveg/terraform init
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
terraform -chdir=mini-5g/fiveg/terraform plan -var='ue_count=3'
```

Le plan doit être examiné avant toute application. Si les changements annoncés sont compris et autorisés, démarre le déploiement (le premier build peut durer plusieurs minutes) :

```bash
terraform -chdir=mini-5g/fiveg/terraform apply -parallelism=2 -var='ue_count=3'
bash mini-5g/fiveg/scripts/wait-ready.sh core
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
```

Les contrôles `wait-ready.sh` vérifient les healthchecks ; celui du gNB attend aussi une preuve de NG Setup dans ses journaux. Lance ensuite un test complet pour un UE :

```bash
bash mini-5g/fiveg/scripts/data-test.sh 1 all
```

Le script découvre l’interface TUN de l’UE, route `172.30.12.10/32` via cette interface, puis teste ping, HTTP/téléchargement et iPerf3 TCP/UDP. Résultat attendu quand l’enregistrement et le plan utilisateur sont fonctionnels : ping 4/4, HTTP 200 et fichier de 1 080 000 octets, puis rapports iPerf3. Répète pour les autres UE avec les numéros `2` et `3`. `healthy` ou un TUN présent ne suffisent pas à eux seuls à garantir le transport N6.

Pour produire des PCAP de courte durée, dans des terminaux séparés pendant le trafic :

```bash
bash mini-5g/fiveg/scripts/capture.sh gnb
bash mini-5g/fiveg/scripts/capture.sh upf
```

Les fichiers sont créés dans `mini-5g/captures/`. Le script capture 45 secondes ; filtres usuels : `sctp port 38412` (N2/NGAP), `udp port 8805` (N4/PFCP) et `udp port 2152` (N3/GTP-U). Une capture doit couvrir un transfert déclenché par l’UE pour prouver le passage des paquets.

### 4. Observer et dashboard commun

Une fois le conteneur dashboard Mini-5G créé par Terraform, démarre l’observer dans un terminal séparé à la racine du dépôt :

```bash
python3 mini-5g/visualization/observer.py
```

L’observer utilise le Docker local et écrit l’état dans `mini-5g/runtime/`; le dashboard lit ce répertoire monté dans son conteneur. L’URL est `http://localhost:8088`. Vérifications de lecture :

```bash
curl -fsS http://localhost:8088/health
curl -fsS http://localhost:8088/api/state
```

`/api/state` doit contenir les seuls conteneurs actuellement présents dans les allowlists `cran-*` et `mini5g-*`, et son âge doit rester inférieur à 30 secondes. L’interface propose les vues « 5G Standalone » et « C-RAN pédagogique ». Les actions d’observation/contrôle sont limitées par une allowlist ; le collecteur n’offre pas d’action sur les conteneurs C-RAN. Le jeton local est généré dans `mini-5g/runtime/token` avec des permissions restrictives : ne le publie pas. Arrête l’observer avec `Ctrl+C` dans ce terminal.

## URLs, ports et identifiants du labo

Les URLs `localhost` s’ouvrent sur la machine qui exécute le daemon Docker. Les ports Mini-5G publiés sont liés à `127.0.0.1`; ils ne sont pas destinés à être exposés à un réseau externe. Les ports C-RAN Prometheus/Grafana ne précisent pas d’adresse hôte dans Terraform et peuvent écouter sur toutes les interfaces : limite l’accès au réseau de laboratoire.

| Environnement / service | Adresse et port | Notes / identifiant |
|---|---|---|
| Dashboard / API commun Mini-5G | `http://localhost:8088` ; `/health`, `/api/state`, `/metrics` | Port hôte `127.0.0.1:8088`. Le collecteur hôte doit tourner. Jeton d’action aléatoire : `mini-5g/runtime/token`, aucun jeton fixe. |
| WebUI Open5GS | `http://localhost:9999` | Compte initial indiqué par le guide : `admin` / `1423`. Rotation du mot de passe avant toute exposition ; connexion interactive non confirmée dans la validation historique. |
| Grafana Mini-5G | `http://localhost:3001` | Image Grafana `11.1.0`; identifiants initiaux usuels `admin` / `admin`, à changer. Le mot de passe peut déjà avoir été modifié dans le volume persistant. |
| Prometheus Mini-5G | `http://localhost:9091` ; cibles `/targets` | Cibles Open5GS, cAdvisor et observer. Pas d’authentification configurée dans ce lab. |
| Grafana C-RAN | `http://localhost:3000` | Image Grafana `11.1.0`; identifiants initiaux usuels `admin` / `admin`, à changer. |
| Prometheus C-RAN | `http://localhost:9090` ; cibles `/targets` | Image Prometheus `2.53.0`; cAdvisor est scrappé sur le réseau de monitoring. |
| RU/DU/CU C-RAN | TCP `8080`, interne aux réseaux Docker | Messages HTTP POST ; aucun port hôte publié pour les composants applicatifs. |
| N2 / N3 / N4 Mini-5G | SCTP `38412` / UDP `2152` / UDP `8805` | Interne entre gNB, AMF, UPF et SMF ; pas de publication hôte. |
| DN Mini-5G | `172.30.12.10:8080` (HTTP), ports iPerf3 `5201–5205` | Réseau Docker N6 interne ; non exposé en port hôte. Le récepteur expérimental TCP/8090 n’est pas démarré par défaut. |

Paramètres radio simulés : PLMN `001/01`, TAC `1`, SST `1`, DNN/APN `internet`, pool PDU `10.45.0.0/16`. Les profils générés par défaut correspondent aux IMSI `001010000000001` à `001010000000003` (jusqu’à `...005` si `ue_count=5`). Les clés USIM **K/OPc** et mots de passe par défaut sont réservés au laboratoire : ne les réutilise jamais hors de ces profils de test et considère toute clé publiée comme compromise. Aucun jeton d’exécution n’est versionné.

## Tests de validation

Exemples de contrôles non destructifs depuis la racine :

```bash
python3 mini-5g/tests/static_check.py
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
bash mini-5g/fiveg/scripts/data-test.sh 1 ping
curl -fsS 'http://localhost:9091/api/v1/targets?state=active'
```

| Contrôle | Critère attendu | État réellement consigné |
|---|---|---|
| Préflight `bash mini-5g/fiveg/scripts/preflight.sh` | Docker Linux, SCTP entre conteneurs, TUN/`NET_ADMIN`, bind UDP/2152 ; ressources temporaires nettoyées | **PASS historique** (2026-12-24), WSL2 + Docker Linux `29.1.3`, Terraform `1.9.8`; aucun `sudo` ou changement de l’hôte. |
| Contrôles statiques, API/WebSocket, Terraform `fmt`/`validate` | Assertions statiques et tests API passent ; HCL formaté/valide | **PASS historique** (2026-12-25) : 93 contrôles statiques, 8 assertions API, `terraform fmt -check -recursive`, `terraform validate`; `promtool check config` et JSON dashboard valides. |
| NG Setup, inscription et sessions UE | NG Setup réussi, registration/PDU dans les logs, TUN présente | **PASS lors des étapes 5–9 historiques** ; ne préjuge pas de l’état courant. |
| Trafic utilisateur standard N6 | Ping 4/4, HTTP et iPerf ; corrélation avec N3 si preuve GTP-U demandée | **PASS lors des étapes 6–9 historiques**, mais le contrôle final consigné le 2026-12-25 a ensuite échoué au ping pour les trois UE ; RLF/contexte PDU absent, cause non résolue. Ne considère donc pas le ping comme actuellement garanti. |
| Observer avec deux environnements et un seul | `/api/state` frais, conteneurs du seul environnement actif visibles | **PASS antérieur** : test API avec fixtures et instantanés live deux environnements / Mini-5G seul ; les conteneurs C-RAN ont été restaurés après l’interruption autorisée. Ces instantanés ne prouvent pas l’état présent. |
| Relais expérimental CU → UE/TUN → DN | Identifiants d’envoi/réception corrélés, PCAP N3/N6 ; panne UPF bloque les nouveaux messages | **PASS spécifique le 2026-12-27** : 16/16 identifiants reçus, 160 paquets dans chaque PCAP ; pendant l’arrêt UPF, aucune nouvelle réception ; après redémarrage UE1, 15 messages reçus. Récepteur TCP/8090 arrêté après l’essai ; ce relais n’est pas lancé par défaut et n’est pas une interface 5G standard. |

Les détails datés se trouvent dans `mini-5g/docs/VALIDATION.txt` et `mini-5g/docs/RAPPORT_FINAL.md`. Les PCAP et journaux runtime historiques ne sont pas inclus dans le snapshot public (`captures/` et `runtime/` sont ignorés) ; ils doivent être régénérés pour une nouvelle validation. Aucun résultat de test ne doit être extrapolé à un nouveau démarrage sans le réexécuter.

### Non vérifié ou non exécuté

- Le workflow GitHub Actions et le build CI des images `:ci` n’ont pas été exécutés. `terraform init -backend=false` a auparavant échoué faute d’accès à `registry.terraform.io`; `terraform validate` a ensuite réussi avec le provider local.
- Le contrôle JavaScript `node --check` n’a pas été exécuté faute de Node.js local. L’interface n’a pas fait l’objet d’une vérification syntaxique dans un navigateur ; aucune capture d’écran ni ouverture visuelle des PCAP dans Wireshark n’a été effectuée.
- La connexion manuelle à la WebUI et la rotation effective des mots de passe Grafana/WebUI ne sont pas établies par les tests consignés.
- Aucun RF réel, smartphone, RSRP/SINR/BLER, F1AP/F1-U ou intégration RU/DU/CU à Open5GS n’a été testé ou n’est implémenté par les composants Python actuels.
- Les tests automatiques C-RAN dédiés sont absents ; ses healthchecks vérifient principalement l’écoute TCP/8080. Les messages HTTP et les vues dashboard ne valident pas un comportement de RAN réel.

## Arrêt, nettoyage et protection des données

Pour arrêter seulement les processus sans détruire les conteneurs, volumes ou state Terraform, arrête d’abord l’observer avec `Ctrl+C`, puis exécute les commandes correspondant aux environnements déployés :

```bash
# Mini-5G : arrêt des conteneurs du lab, sans suppression
docker ps --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker stop

# C-RAN cran-iac configuré ici avec trois RU : arrêt sans suppression
docker stop cran-ru-1 cran-ru-2 cran-ru-3 cran-du cran-cu cran-cadvisor cran-prometheus cran-grafana
```

Pour reprendre après un arrêt, démarre les conteneurs existants avec `docker ps -a --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker start` et, pour C-RAN, les noms `cran-*` correspondants. Si certains conteneurs n’existent pas, retire-les de la commande. Un arrêt manuel n’efface aucune donnée ; MongoDB utilise le volume `mini5g-mongo_data`.

La destruction Terraform est irréversible pour les données portées par les volumes. Prévisualise et examine séparément chaque racine ; les commandes ci-dessous ne sont que des exemples à lancer après sauvegarde et confirmation :

```bash
terraform -chdir=mini-5g/fiveg/terraform plan -destroy -var='ue_count=3'
# Seulement après validation explicite du plan :
terraform -chdir=mini-5g/fiveg/terraform destroy -var='ue_count=3'

terraform -chdir=cran-iac plan -destroy -var='ru_count=3'
# Seulement après validation explicite du plan :
terraform -chdir=cran-iac destroy -var='ru_count=3'
```

Le destroy Mini-5G supprime notamment les conteneurs et le volume MongoDB contenant les profils abonnés ; exporter les données avant si elles doivent être conservées. Ne lance pas un `destroy` depuis une racine dont le state n’est pas celui des ressources ciblées. Les images déclarées `keep_locally = true` sont conservées dans le cache Docker, mais le plan reste à vérifier.

## Dépannage

- **Préflight SCTP/TUN en échec :** vérifie que le contexte `docker` pointe vers un daemon Linux, que `/dev/net/tun` est disponible et que Docker accepte `NET_ADMIN`. Le script ne charge pas de module noyau et ne modifie pas l’hôte ; utilise une VM Ubuntu si WSL2 ne fournit pas les capacités nécessaires.
- **Port déjà occupé :** inspecte `ss -ltn` et les mappings Docker. Ports usuels à vérifier : Mini-5G `8088`, `9999`, `3001`, `9091` ; C-RAN `3000`, `9090`. Les services C-RAN exposés sans IP de bind peuvent être visibles au-delà de localhost.
- **NG Setup absent :** vérifie `docker logs mini5g-gnb`, `docker logs mini5g-amf` et `docker exec mini5g-gnb ss -an -A sctp`. L’association gNB–AMF doit être établie sur SCTP/38412 ; examine le plan avant tout redémarrage ou nouvel `apply`.
- **Pas de session ou ping N6 en échec :** regarde `docker logs mini5g-ue-1`, `docker logs mini5g-gnb`, `docker logs mini5g-amf`, puis `docker exec mini5g-ue-1 ip -o -4 addr show` et `ip route get 172.30.12.10` dans le conteneur UE. Une interface `uesimtun0` ou un état `healthy` n’est pas une preuve de trafic ; le script `data-test.sh` impose la route par le TUN avant le ping.
- **Dashboard sans données ou périmées :** assure-toi que `python3 mini-5g/visualization/observer.py` tourne dans son terminal et que `/api/state` est récent. Vérifie que le daemon Docker contient les noms `cran-*` / `mini5g-*` et que `mini5g-dashboard` est sain.
- **Terraform propose un remplacement/destruction inattendu :** n’applique pas. Vérifie la racine `-chdir`, la variable (`ue_count` ou `ru_count`), le provider et le state ; ne contourne pas l’écart avec un `-auto-approve`.

## Arborescence utile

```text
cran-iac/                         C-RAN d’origine, Terraform et monitoring
cran-simulation/                  seconde racine source, omise du dépôt combiné
mini-5g/fiveg/configs/            configurations Open5GS et UERANSIM
mini-5g/fiveg/docker/             Dockerfiles et application du dashboard
mini-5g/fiveg/scripts/            préflight, readiness, trafic, captures, seed
mini-5g/fiveg/terraform/          state de déploiement Mini-5G
mini-5g/monitoring/               Prometheus, alertes et dashboard Grafana
mini-5g/visualization/observer.py inventaire commun hôte
mini-5g/integration/              relais expérimental, facultatif
mini-5g/tests/                    tests statiques et API/WebSocket
mini-5g/docs/                     TP, validation datée et rapport final
```