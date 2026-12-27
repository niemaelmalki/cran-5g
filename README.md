# C-RAN pédagogique avec Infrastructure as Code

[![terraform-ci](https://github.com/niemaelmalki/cran-5g/actions/workflows/cran-iac.yml/badge.svg)](https://github.com/niemaelmalki/cran-5g/actions/workflows/cran-iac.yml)
[![mini5g-ci](https://github.com/niemaelmalki/cran-5g/actions/workflows/mini-5g-ci.yml/badge.svg)](https://github.com/niemaelmalki/cran-5g/actions/workflows/mini-5g-ci.yml)

**Le cœur de ce projet est [`cran-iac/`](cran-iac/)** : une simulation pédagogique d’architecture C-RAN (RU, DU, CU), provisionnée avec Terraform et Docker et supervisée avec Prometheus et Grafana.

[`mini-5g/`](mini-5g/) est une **extension expérimentale facultative** : un laboratoire 5G Standalone (Open5GS et UERANSIM) qui complète le projet par l’étude de la signalisation et du plan utilisateur 5G. Elle ne remplace pas `cran-iac` et n’est pas nécessaire pour l’utiliser.

**Sommaire :** [Architecture](#architecture) · [Responsabilités](#responsabilités-de-chaque-environnement) · [Prérequis](#1-prérequis-généraux) · [Démarrer cran-iac](#2-installation-et-démarrage-de-cran-iac) · [Vérifier cran-iac](#3-vérification-de-lenvironnement-principal) · [cran-iac seul](#utiliser-le-projet-principal-sans-lextension) · [Démarrer mini-5g](#4-installation-et-démarrage-de-mini-5g-facultatif) · [Vérifier mini-5g](#5-vérification-de-lextension) · [Limites](#relations-et-limites)

## Architecture

Le dépôt est organisé autour d’un seul guide de référence (ce fichier). Le projet principal peut être construit et testé entièrement avant de décider de déployer l’extension.

```mermaid
flowchart TB
  subgraph CRAN["PROJET PRINCIPAL — cran-iac/"]
    direction LR
    RU["RU Python (1 à 5)"] -->|"HTTP :8080<br/>cran-fronthaul"| DU["DU Python"]
    DU -->|"HTTP :8080<br/>cran-midhaul"| CU["CU Python"]
    MON["cAdvisor → Prometheus → Grafana<br/>cran-monitoring"]
  end

  subgraph SA["EXTENSION FACULTATIVE — mini-5g/"]
    direction LR
    UE["UE UERANSIM"] -->|"radio simulée (RLS)"| GNB["gNB UERANSIM"]
    GNB -->|"N2"| CORE["Cœur Open5GS<br/>(AMF, SMF, ...) + MongoDB"]
    GNB -->|"N3"| UPF["UPF Open5GS"]
    CORE -->|"N4"| UPF
    UPF -->|"N6"| DN["Data Network de test"]
  end

  CU -. "relais manuel des journaux (facultatif)" .-> UE
  OBS["observer.py (hôte)"] -. "lit l’état Docker" .-> CRAN
  OBS -. "lit l’état Docker" .-> SA
  OBS -->|"state.json"| DASH["Dashboard de l’extension :8088"]
```

Les deux environnements ont des **racines Terraform, des states et des réseaux Docker distincts**. Les traits pointillés ne sont pas des interfaces réseau 5G :

- L’observer lit l’état des conteneurs `cran-*` et `mini5g-*` pour l’afficher dans le dashboard. Il ne relie pas les réseaux.
- Le [relais facultatif](#relais-applicatif-cu--ue--dn) recopie des lignes de journal du CU sous forme de requêtes HTTP émises par UE1. Le trafic peut traverser N3 et N6 dans la simulation, mais le relais lui-même n’est pas une interface F1, N2 ou N3.
- Une seule racine Terraform C-RAN est conservée : `cran-iac/`. L’ancienne copie `cran-simulation/` n’est pas présente dans le dépôt, afin d’éviter les conflits de noms et de réseaux Docker.

## Responsabilités de chaque environnement

| | Projet principal `cran-iac/` | Extension `mini-5g/` |
|---|---|---|
| Objectif | Découpage C-RAN et Infrastructure as Code | Expérimentation 5G Standalone |
| Racine Terraform | `cran-iac/` | `mini-5g/fiveg/terraform/` |
| Composants | RU (1 à 5, 1 par défaut), DU, CU en Python | Open5GS, MongoDB, WebUI, gNB et 1 à 5 UE UERANSIM (3 par défaut), Data Network |
| Échanges | Messages HTTP | NGAP, PFCP, GTP-U, trafic IP de test |
| Supervision | cAdvisor, Prometheus, Grafana (source de données préconfigurée, sans tableau de bord fourni) | cAdvisor, Prometheus, alertes, tableau de bord Grafana, dashboard web |
| Dépend de l’autre | Non | Non |

### Ce qu’apporte l’extension 5G SA

- Observer l’inscription d’un UE et l’établissement d’une session PDU.
- Tester le trafic jusqu’au Data Network (ping, HTTP, iPerf3).
- Capturer et analyser NGAP (N2), PFCP (N4) et GTP-U (N3).
- Expérimenter des pannes de fonctions réseau et suivre les métriques.

Ces apports complètent l’étude du découpage RU/DU/CU et de l’automatisation, qui reste portée par `cran-iac`.

## 1. Prérequis généraux

- Linux avec un daemon Docker accessible par `/var/run/docker.sock` (Ubuntu 24.04, ou WSL2 avec Docker Desktop), sans `sudo` dans les exemples.
- Git et Terraform `>= 1.5` (version `1.9.8` utilisée lors des essais).
- Un accès réseau pour télécharger providers et images.
- `curl` pour les vérifications.

Le provider Docker du projet principal est `kreuzwerker/docker ~> 3.0`. L’extension a des [prérequis supplémentaires](#prérequis-supplémentaires). Terraform 1.9.8 est une version de référence commune aux deux environnements.

### Installation des outils sur Ubuntu

Sur une VM Ubuntu 24.04 neuve, installez les outils de base et Docker si ce dernier n’est pas déjà installé :

```bash
sudo apt update
sudo apt install -y git curl ca-certificates gnupg unzip iproute2 docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

Déconnectez-vous puis reconnectez-vous pour prendre en compte le groupe Docker (ce groupe donne des droits privilégiés sur la machine). Sous WSL2 avec Docker Desktop, activez plutôt l’intégration WSL de votre distribution dans Docker Desktop ; n’installez pas un second daemon si celui existant fonctionne déjà.

Si Terraform n’est pas installé, voici une installation locale de la version de référence pour Linux x86-64 ou ARM64, depuis les archives officielles HashiCorp. Les sommes SHA-256 sont vérifiées avant l’installation :

```bash
TF_VERSION=1.9.8
case "$(uname -m)" in
  x86_64) TF_ARCH=amd64 ;;
  aarch64|arm64) TF_ARCH=arm64 ;;
  *) echo "Architecture non couverte par cet exemple"; exit 1 ;;
esac
(
  set -e
  TMP_DIR=$(mktemp -d)
  trap 'rm -rf "$TMP_DIR"' EXIT
  cd "$TMP_DIR"
  ARCHIVE="terraform_${TF_VERSION}_linux_${TF_ARCH}.zip"
  BASE="https://releases.hashicorp.com/terraform/${TF_VERSION}"
  curl -fLO "$BASE/$ARCHIVE"
  curl -fLO "$BASE/terraform_${TF_VERSION}_SHA256SUMS"
  awk -v archive="$ARCHIVE" '$2 == archive { print }' "terraform_${TF_VERSION}_SHA256SUMS" | sha256sum -c -
  unzip "$ARCHIVE"
  sudo install -m 0755 terraform /usr/local/bin/terraform
)
```

Vérifiez l’environnement avant de cloner :

```bash
git --version
docker version
docker info --format 'OS={{.OSType}} CPU={{.NCPU}} RAM={{.MemTotal}}'
terraform version
curl --version
```

Le daemon doit indiquer `linux`. Les commandes des étapes suivantes ne nécessitent pas `sudo` lorsque Docker est accessible.

### Récupération du dépôt

```bash
git clone https://github.com/niemaelmalki/cran-5g.git
cd cran-5g
```

Toutes les commandes suivantes se lancent depuis la racine `cran-5g/`, sauf indication contraire. Les fichiers de verrouillage Terraform sont fournis : conservez-les et ne copiez jamais le state d’un environnement dans l’autre.

## 2. Installation et démarrage de `cran-iac`

Avant de commencer, vérifiez que les noms `cran-*`, les sous-réseaux `172.20.0.0/24`, `172.21.0.0/24`, `172.22.0.0/24` et les ports `3000` et `9090` sont libres (`docker ps -a`, `docker network ls`). Si un déploiement C-RAN existe déjà, utilisez son state et non une seconde copie.

```bash
docker ps -a
docker network ls
ip -4 route
ss -ltn
terraform -chdir=cran-iac init
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac validate
terraform -chdir=cran-iac plan -var='ru_count=3'
```

Relisez le plan, puis appliquez :

```bash
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=3'
```

Sans `-var`, `ru_count` vaut `1`. Repassez la même valeur aux `plan`, `apply` et `destroy` suivants.

### Construction des applications et images C-RAN

Terraform récupère les images `python:3.12-alpine`, `gcr.io/cadvisor/cadvisor:v0.49.1`, `prom/prometheus:v2.53.0` et `grafana/grafana:11.1.0`. Les scripts Python de `cran-iac/apps/` sont montés en lecture seule dans les conteneurs : aucun Dockerfile ni build Python local n’est nécessaire.

Pour pré-télécharger les images (facultatif, Terraform le fait sinon) :

```bash
docker pull python:3.12-alpine
docker pull gcr.io/cadvisor/cadvisor:v0.49.1
docker pull prom/prometheus:v2.53.0
docker pull grafana/grafana:11.1.0
docker images
```

Pour examiner les ressources gérées :

```bash
terraform -chdir=cran-iac state list
docker network inspect cran-fronthaul cran-midhaul cran-monitoring
```

Exemple de mise à l’échelle vers cinq RU : relisez le plan avant l’application.

```bash
terraform -chdir=cran-iac plan -var='ru_count=5'
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=5'
```

Les autres exemples supposent trois RU ; revenez à `ru_count=3` avec un nouveau plan et un apply si vous avez testé cette option.

## 3. Vérification de l’environnement principal

```bash
docker ps -a --filter 'name=^/cran-'
docker logs --tail 5 cran-ru-1
docker logs --tail 5 cran-du
docker logs --tail 5 cran-cu
terraform -chdir=cran-iac output
curl -fsS http://localhost:9090/api/v1/targets
curl -fsS http://localhost:3000/api/health
```

Résultats attendus :

- Avec `ru_count=3` : `cran-ru-1` à `cran-ru-3`, `cran-du`, `cran-cu`, `cran-cadvisor`, `cran-prometheus` et `cran-grafana` en marche.
- `cran-ru-1` journalise `envoyé #…`, `cran-du` journalise `reçu : …` et `cran-cu` journalise `[CU] Reçu : DU:RU… message …`.
- Dans la réponse de Prometheus, la cible `cadvisor` est `up`. Les applications RU/DU/CU n’exposent pas de métriques propres.

| Service | Adresse | Remarque |
|---|---|---|
| Grafana | `http://localhost:3000` | `admin` / `admin` par défaut, à changer |
| Prometheus | `http://localhost:9090` | Sans authentification configurée |
| RU, DU, CU | TCP `8080` | Réseaux Docker uniquement (les RU émettent sans écouter) |

### Visualisation Grafana et Prometheus

Dans Prometheus (`http://localhost:9090`), ouvrez **Status → Targets**, puis utilisez l’interface de requêtes. Dans Grafana (`http://localhost:3000`), changez le mot de passe initial et ouvrez **Explore** avec la source Prometheus préconfigurée. Aucun dashboard C-RAN personnalisé n’est livré par le projet principal ; créez des panneaux à partir des métriques cAdvisor disponibles.

Exemples de requêtes PromQL :

```promql
up{job="cadvisor"}
container_memory_usage_bytes
rate(container_cpu_usage_seconds_total[1m])
```

Les métriques cAdvisor concernent les conteneurs, pas une liaison radio.

Pour observer le flux en continu (arrêt avec Ctrl+C) :

```bash
docker logs -f --tail 10 cran-cu
```

> **Sécurité :** les ports `3000` et `9090` ne sont pas limités à `127.0.0.1`. Ils peuvent être joignables depuis le réseau.

## Utiliser le projet principal sans l’extension

Les sections [1](#1-prérequis-généraux) à [3](#3-vérification-de-lenvironnement-principal) suffisent. Vous n’avez besoin **ni** du préflight SCTP/TUN, **ni** d’un environnement Python sur l’hôte, **ni** de l’observer, **ni** d’aucune image de `mini-5g`.

Arrêt et reprise sans supprimer les conteneurs :

```bash
docker ps --filter 'name=^/cran-' --format '{{.Names}}' | xargs -r docker stop
docker ps -a --filter 'name=^/cran-' --format '{{.Names}}' | xargs -r docker start
```

Ces commandes visent tous les conteneurs dont le nom commence par `cran-` : vérifiez qu’ils appartiennent à ce laboratoire.

Suppression des ressources (optionnelle, à ne pas exécuter pour un simple arrêt) : sauvegardez d’abord les données utiles, vérifiez le state et relisez le plan. Les images avec `keep_locally = true` restent dans le cache Docker.

```bash
terraform -chdir=cran-iac plan -destroy -var='ru_count=3'
terraform -chdir=cran-iac destroy -var='ru_count=3'
```

## 4. Installation et démarrage de `mini-5g` (facultatif)

`cran-iac` n’a pas besoin d’être démarré.

La suite constitue la documentation complète de cette extension. Elle s’ajoute au projet principal sans en modifier le code Python, le state Terraform ni les réseaux.

### Prérequis supplémentaires

- Terraform `>= 1.5, < 2.0` ; provider `kreuzwerker/docker 4.2.0`.
- Docker avec SCTP, `/dev/net/tun` et `CAP_NET_ADMIN`.
- `bash`, `python3` (3.12 recommandé), `ip`, `ss`, `free`.
- Plusieurs Gio d’espace libre (`df -h`, `docker system df`) ; la première compilation d’Open5GS et d’UERANSIM est longue.
- Sous-réseaux `172.30.10.0/24` à `172.30.13.0/24` et ports `3001`, `8088`, `9091`, `9999` libres.

### Installation des dépendances supplémentaires

Sous Ubuntu/WSL2, installez les outils de l’hôte manquants :

```bash
sudo apt update
sudo apt install -y python3 python3-venv iproute2 procps
python3 --version
ip -4 route
ss -ltn
free -h
df -h
docker system df
```

Versions fixées par le laboratoire : Ubuntu 24.04 (images de build), Open5GS v2.7.6, UERANSIM v3.2.8, MongoDB 7.0.16, Node.js WebUI 22.14.0, Prometheus 2.53.0, Grafana 11.1.0 et cAdvisor 0.54.1. Le build des images embarque les dépendances ; aucune installation native d’Open5GS, UERANSIM ou MongoDB sur l’hôte n’est nécessaire.

### Préflight

```bash
bash mini-5g/fiveg/scripts/preflight.sh
```

Le script teste SCTP, TUN et le port UDP/2152 dans des conteneurs temporaires (image `python:3.12.9-slim`), puis les supprime. Il crée `mini-5g/runtime/` et `mini-5g/captures/`. Exécutez-le avant le premier `apply`. En cas d’échec sous WSL2, une VM Linux peut être nécessaire.

### Construction et déploiement

Le déploiement normal construit automatiquement cinq images locales : `mini5g-core:1.0`, `mini5g-ran:1.0`, `mini5g-webui:1.0`, `mini5g-dn:1.0` et `mini5g-dashboard:1.0`. Il tire également les images MongoDB et de supervision.

Pour **tester uniquement la construction** en dehors de Terraform (optionnel, non requis pour déployer), utilisez les mêmes contextes que le workflow CI. Les tags `:ci` sont différents des images de déploiement ; un apply peut donc reconstruire les images :

```bash
(
  set -e
  for image in core ran webui dn dashboard; do
    docker build -t "mini5g-$image:ci" "mini-5g/fiveg/docker/$image"
  done
)

docker run --rm --entrypoint /opt/open5gs/bin/open5gs-amfd mini5g-core:ci -v
docker run --rm --entrypoint /opt/ueransim/nr-ue mini5g-ran:ci --version
```

Si l’un des builds échoue, consultez son erreur avant de poursuivre. Pour construire **et** déployer l’environnement complet, utilisez Terraform :

```bash
terraform -chdir=mini-5g/fiveg/terraform init
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
terraform -chdir=mini-5g/fiveg/terraform plan -var='ue_count=3'
```

Relisez le plan, puis appliquez :

```bash
terraform -chdir=mini-5g/fiveg/terraform apply -parallelism=2 -var='ue_count=3'
terraform -chdir=mini-5g/fiveg/terraform output
docker ps -a --filter 'name=^/mini5g-'
```

`ue_count` est un entier de 1 à 5, avec 3 par défaut. Gardez la valeur choisie cohérente lors des plans, applications et destructions. La première compilation peut prendre plusieurs minutes ou davantage. Ne lancez pas plusieurs builds et déploiements concurrents sur un poste limité.

### Observer et dashboard

Dans un terminal séparé, laissez tourner :

```bash
python3 mini-5g/visualization/observer.py
```

Sans l’observer, le dashboard ne reçoit pas l’état actualisé et l’alerte Prometheus `ObserverStale` peut se déclencher. L’observer utilise les modules standard Python et le CLI Docker ; il écrit dans `mini-5g/runtime/state.json` et doit rester actif pendant la démonstration. Le dashboard est déjà construit et servi par son conteneur, sans commande npm ni serveur front-end supplémentaire. Ses actions sont limitées aux conteneurs Mini-5G autorisés ; il ne pilote pas C-RAN.

## 5. Vérification de l’extension

```bash
bash mini-5g/fiveg/scripts/wait-ready.sh core
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
bash mini-5g/fiveg/scripts/data-test.sh 1 all
bash mini-5g/fiveg/scripts/data-test.sh 2 all
bash mini-5g/fiveg/scripts/data-test.sh 3 all
curl -fsS http://localhost:8088/health
curl -fsS http://localhost:8088/api/state
```

`data-test.sh` route `172.30.12.10` par l’interface 5G de l’UE, puis teste ping, HTTP et iPerf3 TCP/UDP. Résultat attendu : ping 4/4, fichier de 1 080 000 octets, puis rapports iPerf3. Les commandes ci-dessus supposent trois UE réellement déployés. Un conteneur `healthy` ne prouve pas à lui seul que le trafic passe.

Vérifiez également les journaux, l’interface PDU et les cibles de supervision :

```bash
docker logs --tail 30 mini5g-amf
docker logs --tail 30 mini5g-gnb
docker logs --tail 30 mini5g-ue-1
docker exec mini5g-gnb ss -an -A sctp
docker exec mini5g-ue-1 ip -o -4 addr show
docker exec mini5g-ue-1 ip route get 172.30.12.10
curl -fsS http://localhost:9091/api/v1/targets
curl -fsS http://localhost:3001/api/health
curl -fsS http://localhost:8088/metrics
```

Pour tester séparément les modes supportés :

```bash
bash mini-5g/fiveg/scripts/data-test.sh 1 ping
bash mini-5g/fiveg/scripts/data-test.sh 1 tcp
bash mini-5g/fiveg/scripts/data-test.sh 1 udp
```

Captures, pendant un transfert, dans des terminaux séparés (45 s, fichiers dans `mini-5g/captures/`) :

```bash
bash mini-5g/fiveg/scripts/capture.sh gnb
bash mini-5g/fiveg/scripts/capture.sh upf
```

Dans un troisième terminal, générez du trafic pendant la capture :

```bash
bash mini-5g/fiveg/scripts/data-test.sh 1 all
ls -lh mini-5g/captures/
```

Si nécessaire, capturez aussi l’AMF avec `bash mini-5g/fiveg/scripts/capture.sh amf`. Les fichiers de capture sont ignorés par Git. Les noms de capture sont fixes : déplacez une capture à conserver avant de relancer le script. Filtres Wireshark : `ngap` (N2), `pfcp` (N4), `gtp` (N3).

### Services de l’extension

| Service | Adresse | Remarque |
|---|---|---|
| Dashboard et API | `http://localhost:8088` | `/health`, `/api/state`, `/metrics` |
| WebUI Open5GS | `http://localhost:9999` | Compte initial indiqué `admin` / `1423` (connexion non vérifiée) |
| Grafana | `http://localhost:3001` | `admin` / `admin` par défaut |
| Prometheus | `http://localhost:9091` | `/targets`, sans authentification |
| N2 / N3 / N4 | SCTP `38412` / UDP `2152` / UDP `8805` | Internes à Docker |
| Data Network | `172.30.12.10` : HTTP `8080`, iPerf3 `5201`–`5205` | Interne à Docker |

Les ports publiés sont liés à `127.0.0.1`. Dans le dashboard, choisissez la vue 5G Standalone ou C-RAN pédagogique. Vérifiez que l’état affiché est récent. Paramètres : PLMN `001/01`, TAC `1`, SST `1`, DNN `internet`, pool PDU `10.45.0.0/16`. Les clés USIM et mots de passe versionnés sont des **valeurs de laboratoire publiques**, à ne jamais réutiliser. Ne partagez pas le jeton `mini-5g/runtime/token`.

### Relais applicatif CU → UE → DN

Démonstration manuelle, qui nécessite les deux environnements, UE1 avec `uesimtun0` et `mini5g-dn`.

Premier terminal :

```bash
docker cp mini-5g/integration/cran_receiver.py mini5g-dn:/tmp/cran_receiver.py
docker exec -it mini5g-dn python3 /tmp/cran_receiver.py
```

Second terminal :

```bash
python3 mini-5g/integration/cran_adapter.py
```

Les mêmes identifiants doivent apparaître des deux côtés. Arrêtez avec `Ctrl+C`. Le récepteur écoute sur `172.30.12.10:8090` ; il n’est pas lancé par Terraform et sa copie est perdue si le conteneur est recréé.

### Arrêt de l’extension

Arrêtez l’observer avec `Ctrl+C`, puis :

```bash
docker ps --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker stop
```

Pour reprendre sans recréer les ressources (vérifiez que les conteneurs appartiennent au laboratoire), démarrez-les, relancez l’observer dans un terminal séparé et réexécutez les vérifications de disponibilité :

```bash
docker ps -a --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker start
bash mini-5g/fiveg/scripts/wait-ready.sh core
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
```

Une reprise après arrêt peut nécessiter un redémarrage ciblé du gNB/UE si la session n’est pas rétablie. Analysez d’abord les journaux.

Pour supprimer, sauvegardez les données nécessaires et relisez d’abord le plan. **La destruction est facultative et peut effacer les volumes**, dont les profils MongoDB. N’exécutez jamais `destroy` pour un simple arrêt.

```bash
terraform -chdir=mini-5g/fiveg/terraform plan -destroy -var='ue_count=3'
terraform -chdir=mini-5g/fiveg/terraform destroy -var='ue_count=3'
```

## Relations et limites

- Aucune radio réelle n’est utilisée.
- La chaîne RU → DU → CU est un **pipeline HTTP pédagogique**. Elle n’implémente pas F1, NGAP ou GTP-U et **n’est pas une chaîne RAN 5G connectée à Open5GS**.
- Le gNB de l’extension est celui d’UERANSIM, indépendant des RU/DU/CU Python.
- UERANSIM ne fournit pas de KPI radio (RSRP, SINR, BLER). Les débits mesurés sont ceux de conteneurs.
- Les deux cAdvisor montent le système hôte : leurs métriques peuvent inclure les conteneurs de l’autre environnement.
- La vue C-RAN du dashboard requiert que l’extension soit déployée. Le dashboard ne pilote pas les conteneurs C-RAN.
- Dans `cran-iac`, conservez `project_name = "cran"` : la configuration de supervision contient ce préfixe en dur. Les variables `fronthaul_subnet` et `midhaul_subnet` sont déclarées mais non utilisées.

## Contrôles et résultats

Contrôles sans déploiement (un accès réseau peut être nécessaire au téléchargement des providers) :

```bash
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac init -backend=false
terraform -chdir=cran-iac validate
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform init -backend=false
terraform -chdir=mini-5g/fiveg/terraform validate
```

Tests Python de l’extension :

```bash
python3 -m venv .venv
. .venv/bin/activate
python -m pip install PyYAML==6.0.2 httpx==0.28.1 -r mini-5g/fiveg/docker/dashboard/requirements.txt
python mini-5g/tests/static_check.py
python mini-5g/tests/api_test.py
deactivate
```

Contrôles complémentaires reproduisant les étapes CI (Node.js local uniquement pour le contrôle JS ; aucun Node.js local requis au déploiement) :

```bash
node --check mini-5g/fiveg/subscribers/seed.js
docker run --rm \
  -v "$PWD/mini-5g/monitoring:/etc/prometheus:ro" \
  --entrypoint /bin/promtool prom/prometheus:v2.53.0 \
  check config /etc/prometheus/prometheus.yml
```

Résultats **historiques**, consignés dans [`VALIDATION.txt`](mini-5g/docs/VALIDATION.txt) et [`RAPPORT_FINAL.md`](mini-5g/docs/RAPPORT_FINAL.md) ; ils ne garantissent pas l’état présent :

- Contrôles de la copie du 27-12-2026 : 93 contrôles statiques, tests API/WebSocket, formatage et validation Terraform des deux racines, syntaxe de 25 fichiers YAML, JSON du dashboard et Bash rapportés comme réussis.
- Préflight, NG Setup, inscription et sessions PDU ont réussi lors des essais documentés.
- Le trafic N6 a réussi à plusieurs reprises, avec aussi des échecs intermittents (perte de lien radio simulé) dont la cause n’est pas établie.
- Le relais CU → DN a réussi lors d’un essai ponctuel du 27-12-2026 (16/16 identifiants, 160 paquets dans chacune des deux captures N3/N6) ; arrêt UPF sans nouvelle livraison, puis 15 réceptions après reprise de UE1.
- Les builds Docker, l’exécution CI et les contrôles Node.js, ShellCheck et promtool n’avaient pas été vérifiés lors de la préparation de la copie. Consultez les badges actuels et réexécutez les tests.
- Les contrôles C-RAN dédiés sont limités : les healthchecks TCP du DU et du CU n’attestent pas à eux seuls du passage des messages.

Les PCAP et journaux de ces essais ne sont pas versionnés. Les workflows GitHub Actions sont suivis par les badges en tête de page. Le déclenchement manuel `integration` de `mini5g-ci` exécute `terraform apply` et `destroy` avec `-auto-approve` : réservez-le à un runner jetable.

## Dépannage

| Symptôme | À vérifier |
|---|---|
| Conflit de noms, réseaux ou ports | `docker ps -a`, `docker network ls`, `ss -ltn` |
| Plan Terraform inattendu | Ne pas appliquer ; vérifier `-chdir`, `ru_count` / `ue_count` et le state |
| Préflight en échec | Daemon Linux, `/dev/net/tun`, `NET_ADMIN`, SCTP |
| NG Setup ou session absente | `docker logs mini5g-gnb`, `mini5g-amf`, `mini5g-ue-1` (un conteneur par commande) |
| Ping N6 en échec | Route via `uesimtun0`, journaux gNB/UE/UPF, captures N3/N6 |
| Relais sans message | Lignes `[CU] Reçu :` dans `cran-cu`, récepteur actif, `uesimtun0` présent |
| Dashboard vide | Observer lancé, `/api/state` récent |

## Arborescence

```text
cran-5g/
├── README.md                 Guide unique du dépôt
├── LICENSE
├── cran-iac/                 PROJET PRINCIPAL
│   ├── apps/                 Applications Python RU/DU/CU
│   ├── main.tf               Réseaux, images, conteneurs
│   ├── variables.tf
│   ├── outputs.tf
│   ├── monitoring.tf         Déploiement de la supervision
│   └── monitoring/           Configurations Prometheus/Grafana
├── mini-5g/                  EXTENSION FACULTATIVE
│   ├── fiveg/
│   │   ├── terraform/        Déploiement 5G SA
│   │   ├── configs/          Configurations Open5GS/UERANSIM
│   │   ├── docker/           Dockerfiles, dashboard
│   │   ├── subscribers/      Profils abonnés de laboratoire
│   │   └── scripts/          Préflight, tests, captures
│   ├── monitoring/           Prometheus, alertes et Grafana
│   ├── visualization/       Observer hôte
│   ├── integration/         Relais applicatif facultatif
│   ├── tests/               Tests statiques et API
│   └── docs/                Rapports et résultats historiques
├── .github/workflows/        Intégration continue
└── docs/images/              Captures choisies sans secrets
```

Les dossiers `mini-5g/runtime/` et `mini-5g/captures/` sont générés localement et exclus de Git, comme les states Terraform et les secrets. Ne publiez jamais les tokens, clés privées, fichiers de sauvegarde ou captures non nettoyées.

## Licence

[MIT](LICENSE)
