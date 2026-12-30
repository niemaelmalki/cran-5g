# C-RAN pédagogique avec Infrastructure as Code

<!-- Remettre ici les badges terraform-ci et mini5g-ci du README actuel -->

Le cœur de ce projet est `cran-iac/` : une simulation pédagogique d’architecture C-RAN (RU, DU, CU), provisionnée avec Terraform et Docker et supervisée avec Prometheus et Grafana.

`mini-5g/` est une extension expérimentale facultative : un laboratoire 5G Standalone (Open5GS et UERANSIM) pour étudier la signalisation et le plan utilisateur 5G. Elle ne remplace pas `cran-iac` et n’est pas nécessaire pour l’utiliser.

## Architecture

```mermaid
flowchart LR
  subgraph CRAN["cran-iac : projet principal"]
    RU["RU 1 à 5"] -->|HTTP| DU -->|HTTP| CU
  end
  subgraph G5["mini-5g : extension facultative"]
    UE["UE1"] -->|RLS| GNB["gNodeB"] -->|N3| UPF -->|N6| DN["Data Network"]
  end
  CU -.->|lignes de journal| AD["cran_adapter.py"]
  AD -.->|HTTP émis par UE1| UE
```

Les deux environnements ont des racines Terraform, des states et des réseaux Docker distincts. Les traits pointillés ne sont pas des interfaces réseau 5G :

- L’observer lit l’état des conteneurs `cran-*` et `mini5g-*` pour le dashboard. Il ne relie pas les réseaux.
- Le relais facultatif recopie des lignes de journal du CU en requêtes HTTP émises par UE1. Ce n’est pas une interface F1, N2 ou N3.

Une seule racine Terraform C-RAN est conservée : `cran-iac/`. L’ancienne copie `cran-simulation/` n’est pas dans le dépôt, pour éviter les conflits de noms et de réseaux.

## Responsabilités de chaque environnement

| | `cran-iac/` (principal) | `mini-5g/` (extension) |
|---|---|---|
| Objectif | Découpage C-RAN et IaC | Expérimentation 5G Standalone |
| Racine Terraform | `cran-iac/` | `mini-5g/fiveg/terraform/` |
| Composants | RU (1 à 5, 1 par défaut), DU, CU en Python | Open5GS, MongoDB, WebUI, gNB, 1 à 5 UE (3 par défaut), Data Network |
| Échanges | HTTP | NGAP, PFCP, GTP-U, IP de test |
| Supervision | cAdvisor, Prometheus, Grafana (sans dashboard fourni) | cAdvisor, Prometheus, alertes, dashboard Grafana et web |
| Dépend de l’autre | Non | Non |

L’extension permet d’observer l’inscription d’un UE et la session PDU, de tester le trafic jusqu’au Data Network (ping, HTTP, iPerf3), d’analyser NGAP, PFCP et GTP-U, et d’expérimenter des pannes.

## 1. Prérequis généraux

- Linux avec un daemon Docker sur `/var/run/docker.sock` (Ubuntu 24.04, ou WSL2 avec Docker Desktop), sans `sudo` dans les exemples.
- Git, `curl`, et Terraform >= 1.5 (1.9.8 utilisée lors des essais).
- Un accès réseau pour les providers et images.

Le provider du projet principal est `kreuzwerker/docker ~> 3.0`.

### Installation sur Ubuntu

```bash
sudo apt update
sudo apt install -y git curl ca-certificates gnupg unzip iproute2 docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

Reconnectez-vous pour prendre en compte le groupe Docker (il donne des droits privilégiés). Avec Docker Desktop, activez plutôt l’intégration WSL et n’installez pas de second daemon.

Installation de Terraform (x86-64 ou ARM64), avec vérification SHA-256 :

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

Vérification (le daemon doit indiquer `linux`) :

```bash
git --version
docker version
docker info --format 'OS={{.OSType}} CPU={{.NCPU}} RAM={{.MemTotal}}'
terraform version
curl --version
```

### Récupération du dépôt

```bash
git clone https://github.com/niemaelmalki/cran-5g.git
cd cran-5g
```

Toutes les commandes se lancent depuis `cran-5g/`. Conservez les fichiers de verrouillage Terraform et ne copiez jamais le state d’un environnement dans l’autre.

## 2. Installation et démarrage de cran-iac

Vérifiez que les noms `cran-*`, les sous-réseaux `172.20.0.0/24` à `172.22.0.0/24` et les ports 3000 et 9090 sont libres. Si un déploiement existe déjà, utilisez son state.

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

Relisez le plan, puis :

```bash
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=3'
```

Sans `-var`, `ru_count` vaut 1. Gardez la même valeur aux `plan`, `apply` et `destroy`.

### Images C-RAN

Terraform récupère `python:3.12-alpine`, `gcr.io/cadvisor/cadvisor:v0.49.1`, `prom/prometheus:v2.53.0` et `grafana/grafana:11.1.0`. Les scripts de `cran-iac/apps/` sont montés en lecture seule : aucun build local.

```bash
# Pré-téléchargement facultatif
docker pull python:3.12-alpine
docker pull gcr.io/cadvisor/cadvisor:v0.49.1
docker pull prom/prometheus:v2.53.0
docker pull grafana/grafana:11.1.0
docker images

# Ressources gérées
terraform -chdir=cran-iac state list
docker network inspect cran-fronthaul cran-midhaul cran-monitoring
```

Mise à l’échelle (les autres exemples supposent trois RU) :

```bash
terraform -chdir=cran-iac plan -var='ru_count=5'
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=5'
```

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

- Avec `ru_count=3` : trois RU, `cran-du`, `cran-cu`, `cran-cadvisor`, `cran-prometheus` et `cran-grafana` en marche.
- La RU journalise `envoyé #…`, la DU `reçu : …`, la CU `[CU] Reçu : DU:RU… message …`.
- La cible Prometheus `cadvisor` est `up`. RU/DU/CU n’exposent pas de métriques propres.

| Service | Adresse | Remarque |
|---|---|---|
| Grafana | http://localhost:3000 | `admin` / `admin`, à changer |
| Prometheus | http://localhost:9090 | Sans authentification |
| RU, DU, CU | TCP 8080 | Réseaux Docker uniquement (les RU n’écoutent pas) |

Dans Grafana, utilisez *Explore* avec la source Prometheus préconfigurée :

```promql
up{job="cadvisor"}
container_memory_usage_bytes
rate(container_cpu_usage_seconds_total[1m])
```

Ces métriques concernent les conteneurs, pas une liaison radio. Flux en continu (Ctrl+C) : `docker logs -f --tail 10 cran-cu`.

**Sécurité :** les ports 3000 et 9090 ne sont pas limités à `127.0.0.1` et peuvent être joignables depuis le réseau.

## Utiliser le projet principal sans l’extension

Les sections 1 à 3 suffisent : pas de préflight SCTP/TUN, ni de Python sur l’hôte, ni d’observer, ni d’image `mini-5g`.

```bash
# Arrêt puis reprise, sans supprimer (vérifiez que les conteneurs cran-* sont ceux du labo)
docker ps --filter 'name=^/cran-' --format '{{.Names}}' | xargs -r docker stop
docker ps -a --filter 'name=^/cran-' --format '{{.Names}}' | xargs -r docker start
```

Suppression facultative (sauvegardez et relisez le plan ; les images `keep_locally` restent en cache) :

```bash
terraform -chdir=cran-iac plan -destroy -var='ru_count=3'
terraform -chdir=cran-iac destroy -var='ru_count=3'
```

## 4. Installation et démarrage de mini-5g (facultatif)

`cran-iac` n’a pas besoin d’être démarré, sauf pour le relais applicatif. L’extension ne modifie ni le code, ni le state, ni les réseaux du projet principal.

### Prérequis supplémentaires

- Terraform >= 1.5, < 2.0 ; provider `kreuzwerker/docker` 4.2.0.
- Docker avec SCTP, `/dev/net/tun` et `CAP_NET_ADMIN`.
- `bash`, `python3` (3.12 recommandé), `ip`, `ss`, `free`.
- Plusieurs Gio libres ; la première compilation est longue.
- Sous-réseaux `172.30.10.0/24` à `172.30.13.0/24`, ports 3001, 8088, 9091, 9999 libres.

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

Versions : Ubuntu 24.04 (build), Open5GS v2.7.6, UERANSIM v3.2.8, MongoDB 7.0.16, Node.js WebUI 22.14.0, Prometheus 2.53.0, Grafana 11.1.0, cAdvisor 0.54.1. Aucune installation native sur l’hôte.

### Préflight

```bash
bash mini-5g/fiveg/scripts/preflight.sh
```

Teste SCTP, TUN et UDP/2152 dans des conteneurs temporaires (`python:3.12.9-slim`) et crée `mini-5g/runtime/` et `mini-5g/captures/`. En cas d’échec sous WSL2, une VM Linux peut être nécessaire.

### Construction et déploiement

Cinq images locales sont construites : `mini5g-core`, `mini5g-ran`, `mini5g-webui`, `mini5g-dn`, `mini5g-dashboard` (tag `1.0`).

Test facultatif des builds, comme la CI :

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

Déploiement :

```bash
terraform -chdir=mini-5g/fiveg/terraform init
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
terraform -chdir=mini-5g/fiveg/terraform plan -var='ue_count=3'
```

Relisez le plan, puis :

```bash
terraform -chdir=mini-5g/fiveg/terraform apply -parallelism=2 -var='ue_count=3'
terraform -chdir=mini-5g/fiveg/terraform output
docker ps -a --filter 'name=^/mini5g-'
```

`ue_count` va de 1 à 5 (3 par défaut). Gardez la même valeur pour plan, apply et destroy.

### Observer et dashboard

Dans un terminal séparé :

```bash
python3 mini-5g/visualization/observer.py
```

Sans l’observer, le dashboard n’est pas actualisé et l’alerte `ObserverStale` peut se déclencher. Il écrit dans `mini-5g/runtime/state.json`. Les actions du dashboard sont limitées aux conteneurs Mini-5G ; il ne pilote pas C-RAN.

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

`data-test.sh` route `172.30.12.10` par l’interface 5G de l’UE puis teste ping, HTTP et iPerf3. Attendu : ping 4/4, fichier de 1 080 000 octets, rapports iPerf3. **Un conteneur `healthy` ne prouve pas que le trafic passe.**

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

Tests séparés : `bash mini-5g/fiveg/scripts/data-test.sh 1 ping` (ou `tcp`, `udp`).

Captures de 45 s, dans des terminaux séparés :

```bash
bash mini-5g/fiveg/scripts/capture.sh gnb
bash mini-5g/fiveg/scripts/capture.sh upf
```

Pendant la capture :

```bash
bash mini-5g/fiveg/scripts/data-test.sh 1 all
ls -lh mini-5g/captures/
```

Pour l’AMF : `capture.sh amf`. Les noms de fichiers sont fixes : déplacez les captures à conserver. Filtres Wireshark : `ngap` (N2), `pfcp` (N4), `gtp` (N3).

### Services de l’extension

| Service | Adresse | Remarque |
|---|---|---|
| Dashboard et API | http://localhost:8088 | `/health`, `/api/state`, `/metrics` |
| WebUI Open5GS | http://localhost:9999 | `admin` / `1423` (connexion non vérifiée) |
| Grafana | http://localhost:3001 | `admin` / `admin` par défaut |
| Prometheus | http://localhost:9091 | `/targets`, sans authentification |
| N2 / N3 / N4 | SCTP 38412 / UDP 2152 / UDP 8805 | Internes à Docker |
| Data Network | 172.30.12.10 : HTTP 8080, iPerf3 5201–5205 | Interne à Docker |

Les ports publiés sont liés à `127.0.0.1`. Le dashboard affiche un schéma global C-RAN → adaptateur → 5G. Paramètres : PLMN 001/01, TAC 1, SST 1, DNN `internet`, pool `10.45.0.0/16`. Les clés USIM versionnées sont des valeurs publiques de laboratoire. Ne partagez pas `mini-5g/runtime/token`.

### Relais applicatif CU → UE → DN

Nécessite les deux environnements et un ping N6 réussi.

```bash
# Terminal 1 : récepteur
docker cp mini-5g/integration/cran_receiver.py mini5g-dn:/tmp/cran_receiver.py
docker exec -it mini5g-dn python3 -u /tmp/cran_receiver.py
```

```bash
# Terminal 2 : adaptateur
python3 mini-5g/integration/cran_adapter.py
```

Les mêmes identifiants doivent apparaître des deux côtés. Le récepteur (`172.30.12.10:8090`) n’est pas lancé par Terraform ; sa copie est perdue si le conteneur est recréé.

L’adaptateur écrit `mini-5g/runtime/adapter.json`, lu par l’observer. Le bloc Adaptateur est vert si le dernier envoi récent a réussi, rouge s’il a échoué, gris s’il est inactif.

- `Connection refused` : vérifiez que le récepteur est lancé.
- `Connection timed out` : testez le ping N6 (session probablement rompue).

## Arrêt et reprise de l’extension

Arrêtez adaptateur, récepteur et observer avec Ctrl+C, puis :

```bash
docker ps --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker stop
```

Reprise :

```bash
docker start mini5g-mongo mini5g-nrf
sleep 10
docker ps -a --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker start
bash mini-5g/fiveg/scripts/wait-ready.sh core
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
```

### Rétablir le plan utilisateur

Si le ping N6 échoue alors que les conteneurs sont `healthy` :

```bash
docker restart mini5g-upf; sleep 10
docker restart mini5g-smf; sleep 15
docker restart mini5g-gnb; sleep 15
docker restart mini5g-ue-1 mini5g-ue-2 mini5g-ue-3
bash mini-5g/fiveg/scripts/wait-ready.sh ue
bash mini-5g/fiveg/scripts/data-test.sh 1 ping
```

Relancez ensuite le récepteur et l’adaptateur.

### Suppression

La destruction peut effacer les volumes, dont les profils MongoDB. Jamais pour un simple arrêt.

```bash
terraform -chdir=mini-5g/fiveg/terraform plan -destroy -var='ue_count=3'
terraform -chdir=mini-5g/fiveg/terraform destroy -var='ue_count=3'
```

## Relations et limites

- Aucune radio réelle.
- RU → DU → CU est un pipeline HTTP pédagogique : pas de F1, NGAP ou GTP-U, et pas de chaîne RAN connectée à Open5GS.
- Le gNB de l’extension est celui d’UERANSIM, indépendant des RU/DU/CU Python.
- Pas de KPI radio (RSRP, SINR, BLER). Les débits sont ceux de conteneurs.
- Les deux cAdvisor montent le système hôte : leurs métriques peuvent inclure les conteneurs de l’autre environnement.
- La vue C-RAN du dashboard requiert l’extension. Le dashboard ne pilote pas C-RAN.
- Conservez `project_name = "cran"` (préfixe en dur dans la supervision). `fronthaul_subnet` et `midhaul_subnet` sont déclarées mais non utilisées.

## Contrôles et résultats

```bash
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac init -backend=false
terraform -chdir=cran-iac validate
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform init -backend=false
terraform -chdir=mini-5g/fiveg/terraform validate

python3 -m venv .venv
. .venv/bin/activate
python -m pip install PyYAML==6.0.2 httpx==0.28.1 -r mini-5g/fiveg/docker/dashboard/requirements.txt
python mini-5g/tests/static_check.py
python mini-5g/tests/api_test.py
deactivate

node --check mini-5g/fiveg/subscribers/seed.js
docker run --rm \
  -v "$PWD/mini-5g/monitoring:/etc/prometheus:ro" \
  --entrypoint /bin/promtool prom/prometheus:v2.53.0 \
  check config /etc/prometheus/prometheus.yml
```

Résultats historiques, qui ne garantissent pas l’état présent :

- Copie du 27-12-2026 : 93 contrôles statiques, tests API/WebSocket, format et validation Terraform, 25 fichiers YAML, JSON du dashboard et Bash rapportés réussis (`VALIDATION.txt`, `RAPPORT_FINAL.md`).
- Préflight, NG Setup, inscription et sessions PDU réussis lors des essais documentés.
- Trafic N6 réussi à plusieurs reprises, avec des échecs intermittents (perte de lien radio simulé) de cause non établie.
- Relais CU → DN le 27-12-2026 : 16/16 identifiants, 160 paquets dans chaque capture N3/N6 ; arrêt UPF sans livraison, puis 15 réceptions après reprise de UE1.
- Essai du 30-12-2026 : 36 envois réussis sur 36 et ping réussi depuis les trois UE. Des pertes de session PDU intermittentes ont été observées, de cause non identifiée.
- Builds Docker, CI, Node.js, ShellCheck et promtool non vérifiés lors de la préparation de la copie. Consultez les badges et réexécutez les tests.

Les healthchecks TCP du DU et du CU ne prouvent pas le passage des messages. Les PCAP et journaux ne sont pas versionnés. Le déclenchement manuel `integration` de `mini5g-ci` exécute `apply` et `destroy` avec `-auto-approve` : réservez-le à un runner jetable.

## Dépannage

| Symptôme | À vérifier |
|---|---|
| Conflit de noms, réseaux ou ports | `docker ps -a`, `docker network ls`, `ss -ltn` |
| Plan Terraform inattendu | Ne pas appliquer ; vérifier `-chdir`, variables et state |
| Préflight en échec | Daemon Linux, `/dev/net/tun`, `NET_ADMIN`, SCTP |
| NG Setup ou session absente | Journaux `mini5g-gnb`, `mini5g-amf`, `mini5g-ue-1` |
| Ping N6 en échec | Route via `uesimtun0`, journaux gNB/UE/UPF, captures N3/N6 |
| `PDU session not found` | Voir « Rétablir le plan utilisateur » |
| Échecs avec les deux supervisions | Essayer `docker stop cran-cadvisor cran-prometheus cran-grafana` (lien non démontré) |
| Relais sans message | Lignes `[CU] Reçu :`, récepteur actif, `uesimtun0` présent |
| Dashboard vide | Observer lancé, `/api/state` récent |

## Arborescence

```text
cran-5g/
├── README.md                 Guide unique du dépôt
├── LICENSE
├── cran-iac/                 PROJET PRINCIPAL
│   ├── apps/                 Applications RU/DU/CU
│   ├── main.tf               Réseaux, images, conteneurs
│   ├── variables.tf
│   ├── outputs.tf
│   ├── monitoring.tf
│   └── monitoring/           Prometheus/Grafana
├── mini-5g/                  EXTENSION FACULTATIVE
│   ├── fiveg/                terraform, configs, docker, subscribers, scripts
│   ├── monitoring/           Prometheus, alertes, Grafana
│   ├── visualization/        Observer hôte
│   ├── integration/          Relais applicatif
│   ├── tests/
│   └── docs/
├── .github/workflows/
└── docs/images/              Captures sans secrets
```

`mini-5g/runtime/` et `mini-5g/captures/` sont locaux et exclus de Git, comme les states et les secrets. Ne publiez jamais tokens, clés privées, sauvegardes ou captures non nettoyées.

## Licence

MIT
