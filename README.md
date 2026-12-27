# Laboratoire `cran-5g` — C-RAN pédagogique et 5G Standalone

Ce dépôt rassemble deux démonstrations indépendantes : le C-RAN RU–DU–CU historique ([dépôt `cran-iac`](https://github.com/niemaelmalki/cran-iac)) et son extension 5G Standalone Open5GS/UERANSIM. Ils partagent seulement un mécanisme d’observation des conteneurs. Un relais applicatif facultatif transporte des journaux CU en HTTP à travers une session UE ; ce relais n’est pas une interface 5G.

> **Limites importantes :** aucune radio réelle n’est utilisée. Les RU/DU/CU Python échangent des messages HTTP et n’implémentent pas F1, NGAP ou GTP-U. UERANSIM fournit une simulation logicielle, pas de KPI radio mesurés (RSRP, SINR, BLER). Les débits mesurés dans les conteneurs ne sont pas des KPI radio.

## Architecture et périmètre

```mermaid
flowchart LR
  subgraph CRAN["C-RAN pédagogique — cran-iac/"]
    RU["RU Python"] -->|"HTTP POST :8080"| DU["DU Python"]
    DU -->|"HTTP POST :8080"| CU["CU Python"]
  end

  subgraph SA["5G SA — mini-5g/"]
    UE["UE UERANSIM"] -->|"RLS simulé"| GNB["gNB UERANSIM"]
    GNB -->|"N2 : NGAP / SCTP 38412"| AMF["Open5GS AMF"]
    GNB -->|"N3 : GTP-U / UDP 2152"| UPF["Open5GS UPF"]
    AMF -->|"N11 / SBI : HTTP/2"| SMF["Open5GS SMF"]
    SMF -->|"N4 : PFCP / UDP 8805"| UPF
    UPF -->|"N6"| DN["DN 172.30.12.10\nHTTP :8080 + récepteur facultatif :8090"]
    CORE["Autres fonctions Open5GS + MongoDB"] --- AMF
  end

  CU -. "docker logs — facultatif" .-> ADAPTER["cran_adapter.py — processus hôte"]
  ADAPTER -->|"HTTP via uesimtun0"| UE

  OBS["observer.py — hôte"] -. "lecture Docker : cran-*" .-> CRAN
  OBS -. "lecture Docker : mini5g-*" .-> SA
  OBS -->|"runtime/state.json + API"| DASH["Dashboard Mini-5G :8088"]
```

Les pointillés vers l’observer représentent uniquement de la **supervision** : il découvre les conteneurs `cran-*` et `mini5g-*`, puis transmet leur état au dashboard. Il ne connecte pas les réseaux des deux laboratoires. Le relais optionnel lit les journaux de `cran-cu`, puis envoie leurs lignes avec `curl` à travers `uesimtun0` et le gNB/UPF vers un récepteur HTTP dans le DN. C’est du trafic applicatif de démonstration — **ni F1, ni N2, ni N3, ni une interface radio**.

La source Mini-5G contenait également `cran-simulation/`, une seconde racine Terraform C-RAN réutilisant les noms `cran-*` et les réseaux `cran-fronthaul`/`cran-midhaul`. Tu as autorisé son retrait de cette copie publique pour éviter ce doublon ; le répertoire est donc volontairement absent. Pour le C-RAN de ce dépôt, la racine unique est `cran-iac/`.

### Coexistence avec un ancien déploiement

Les conteneurs C-RAN utilisent les noms `cran-cu`, `cran-du`, `cran-ru-N`, `cran-cadvisor`, `cran-prometheus` et `cran-grafana`. Ses réseaux sont `cran-fronthaul` (`172.20.0.0/24`), `cran-midhaul` (`172.21.0.0/24`) et `cran-monitoring` (`172.22.0.0/24`). Mini-5G utilise le préfixe `mini5g-` et les réseaux `mini5g-core` (`172.30.10.0/24`), `mini5g-ran` (`172.30.11.0/24`), `mini5g-n6` (`172.30.12.0/24`) et `mini5g-monitor` (`172.30.13.0/24`). Les plages ne se chevauchent pas entre ces fichiers, mais un ancien déploiement portant les mêmes noms Docker/réseaux ou utilisant les mêmes ports hôte peut bloquer la création. Les states Terraform ne détectent pas la propriété de ressources créées par un autre state : vérifie `docker ps -a`, `docker network ls` et le plan avant tout `apply`.

## Prérequis et versions

- Linux avec un daemon Docker Linux (Ubuntu 24.04 ou WSL2/Docker Desktop), Terraform et Python 3.12. Les exemples supposent un accès Docker sans `sudo`.
- Docker doit autoriser SCTP, `/dev/net/tun` et `CAP_NET_ADMIN`. Si le préflight échoue sous WSL2, une VM Linux peut être nécessaire.
- Terraform de référence : `1.9.8`. C-RAN demande Terraform `>=1.5` et provider `kreuzwerker/docker ~>3.0`; Mini-5G demande Terraform `>=1.5,<2.0` et provider `kreuzwerker/docker 4.2.0`. Les `.terraform.lock.hcl` sont conservés.
- Versions fixées par les définitions du laboratoire : Open5GS `v2.7.6`, UERANSIM `v3.2.8`, MongoDB `7.0.16`, Node.js WebUI `22.14.0`, Prometheus `2.53.0`, Grafana `11.1.0`, cAdvisor Mini-5G `0.54.1`; cAdvisor C-RAN utilise `v0.49.1`. Le préflight utilise `python:3.12.9-slim`; les RU/DU/CU C-RAN utilisent `python:3.12-alpine`.
- Prévoir plusieurs Gio libres pour les images et les builds Open5GS/UERANSIM. Avant un build, consulte `df -h` et `docker system df`. Ce dépôt n’exécute aucun `docker system prune`.
- Les tests Python utilisent `PyYAML==6.0.2`, les dépendances de `mini-5g/fiveg/docker/dashboard/requirements.txt` et `httpx==0.28.1`. Node.js est requis pour `node --check` du seed JavaScript.

### Récupération et dépendances de test

Après la publication du dépôt, l’URL cible sera `https://github.com/niemaelmalki/cran-5g.git` :

```bash
git clone https://github.com/niemaelmalki/cran-5g.git
cd cran-5g
python3 -m venv .venv
. .venv/bin/activate
python -m pip install PyYAML==6.0.2 httpx==0.28.1
python -m pip install -r mini-5g/fiveg/docker/dashboard/requirements.txt
```

Les commandes des sections suivantes se lancent depuis la racine `cran-5g/`. `terraform init` télécharge les providers ; le premier préflight tire une image Docker et les premiers `apply` construisent plusieurs images. Demande l’espace et le réseau nécessaires avant de les lancer sur une machine limitée.

## Démarrage pas à pas

### 1. Préflight Docker / SCTP / TUN

```bash
bash mini-5g/fiveg/scripts/preflight.sh
```

Le script examine les outils, le daemon, les routes et les ports. Il télécharge `python:3.12.9-slim`, crée un réseau et un conteneur de test nommés de façon unique, valide SCTP entre conteneurs, TUN avec `NET_ADMIN` et bind UDP/2152, puis nettoie ces seules ressources temporaires. Il crée aussi les répertoires locaux `mini-5g/runtime/` et `mini-5g/captures/`. Il ne lance pas `sudo` et n’exécute pas Terraform.

### 2. C-RAN

Vérifie d’abord que les noms Docker et les plages réseau ne sont pas déjà utilisés par un autre déploiement. Si tu as déjà le TP `cran-iac`, utilise son state existant ; ne réimporte pas les conteneurs en lançant une deuxième racine Terraform.

```bash
terraform -chdir=cran-iac init
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac validate
terraform -chdir=cran-iac plan -var='ru_count=3'
```

Après lecture du plan et confirmation que ce state possède bien les ressources visées :

```bash
terraform -chdir=cran-iac apply -parallelism=2 -var='ru_count=3'
docker ps -a --filter 'name=^/cran-'
docker logs --tail 20 cran-cu
```

`ru_count` vaut `1` par défaut (valeurs autorisées : 1–5). Les messages périodiques RU/DU/CU sont HTTP sur le port TCP interne `8080`. Grafana C-RAN est sur `http://localhost:3000`, Prometheus sur `http://localhost:9090`; ces ports ne sont pas bindés à `127.0.0.1` dans la configuration C-RAN, donc protège-les du réseau non fiable.

### 3. 5G Standalone

```bash
terraform -chdir=mini-5g/fiveg/terraform init
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
terraform -chdir=mini-5g/fiveg/terraform plan -var='ue_count=3'
```

Examine soigneusement le plan et ses destructions/remplacements avant tout `apply`. Après autorisation, le premier build Open5GS/UERANSIM peut prendre longtemps :

```bash
terraform -chdir=mini-5g/fiveg/terraform apply -parallelism=2 -var='ue_count=3'
bash mini-5g/fiveg/scripts/wait-ready.sh core
bash mini-5g/fiveg/scripts/wait-ready.sh gnb
bash mini-5g/fiveg/scripts/wait-ready.sh ue
bash mini-5g/fiveg/scripts/data-test.sh 1 all
```

Le test `all` découvre le TUN de l’UE, route `172.30.12.10/32` via ce TUN, puis teste ping, HTTP/téléchargement et iPerf3 TCP/UDP. Résultat attendu si le plan de données fonctionne : ping 4/4, HTTP 200 et fichier `1 080 000` octets, puis résultats iPerf3. Recommence avec `2` et `3` pour les autres UE. Un healthcheck sain ou un TUN présent ne suffit pas à prouver le trafic N6.

Pour une capture pendant le trafic, dans deux terminaux séparés :

```bash
bash mini-5g/fiveg/scripts/capture.sh gnb
bash mini-5g/fiveg/scripts/capture.sh upf
```

Le script conserve les PCAP sous `mini-5g/captures/` (ignoré par Git) ; chaque capture dure 45 secondes. Filtres utiles : `sctp port 38412` (N2), `udp port 8805` (PFCP/N4), `udp port 2152` (GTP-U/N3). Le transfert UE doit avoir lieu pendant la capture.

### 4. Observer les deux environnements

Après création du dashboard Mini-5G par Terraform, lance l’observer **sur l’hôte**, depuis la racine du dépôt :

```bash
python3 mini-5g/visualization/observer.py
```

Il interroge le daemon Docker et écrit `mini-5g/runtime/state.json`; l’application dashboard lit ce répertoire partagé. Ouvre `http://localhost:8088` et vérifie :

```bash
curl -fsS http://localhost:8088/health
curl -fsS http://localhost:8088/api/state
```

L’API rend visibles les conteneurs présents/connus de chaque environnement même si l’autre est arrêté. Les actions sont limitées par allowlist et aux conteneurs Mini-5G autorisés ; l’observer ne contrôle pas les conteneurs C-RAN. Le jeton d’action local `mini-5g/runtime/token` est un secret généré à l’exécution : ne le copie pas dans Git, une capture ou un rapport. Termine l’observer par `Ctrl+C`.

### 5. Relais applicatif facultatif CU → UE → DN

Ce test nécessite les deux environnements en marche, `cran-cu`, un UE1 inscrit avec session PDU/TUN, le gNB/UPF, et le conteneur `mini5g-dn`. Le DN sert déjà HTTP sur `8080`; le récepteur expérimental écoute séparément TCP/8090 sur l’adresse N6. Il n’est **pas** lancé par Terraform.

Dans un premier terminal, copie le petit serveur dans le conteneur DN puis lance-le au premier plan :

```bash
docker cp mini-5g/integration/cran_receiver.py mini5g-dn:/tmp/cran_receiver.py
docker exec -it mini5g-dn python3 /tmp/cran_receiver.py
```

Dans un second terminal à la racine du dépôt :

```bash
python3 mini-5g/integration/cran_adapter.py
```

L’adaptateur ajoute une route de test dans UE1, lit les nouvelles lignes de logs `cran-cu`, leur attribue un identifiant et envoie un POST HTTP à `172.30.12.10:8090` en liant `curl` à `uesimtun0`. Observe les identifiants correspondants dans les deux terminaux ; arrête les deux processus avec `Ctrl+C`. Le conteneur DN peut être recréé : la copie sous `/tmp` est alors perdue. Ce relais n’est ni une intégration RU/DU/CU standardisée, ni activé par défaut.

## URLs, ports et identifiants

| Service | Adresse | Portée / remarque |
|---|---|---|
| Dashboard Mini-5G et API | `http://localhost:8088` | Hôte `127.0.0.1`; routes `/health`, `/api/state`, `/metrics`. Observer requis pour les données. |
| WebUI Open5GS | `http://localhost:9999` | Hôte `127.0.0.1`; compte initial historique `admin` / `1423`, non vérifié par connexion manuelle. |
| Grafana Mini-5G | `http://localhost:3001` | Hôte `127.0.0.1`; défaut Grafana `admin` / `admin` si inchangé. |
| Prometheus Mini-5G | `http://localhost:9091` | Hôte `127.0.0.1`; `/targets`. Pas d’authentification configurée pour ce lab. |
| Grafana C-RAN | `http://localhost:3000` | Image Grafana `11.1.0`; défaut `admin` / `admin` si inchangé. Port non limité à localhost par Terraform. |
| Prometheus C-RAN | `http://localhost:9090` | Image Prometheus `2.53.0`; port non limité à localhost par Terraform. |
| Applications RU/DU/CU | TCP `8080` | HTTP interne aux réseaux Docker C-RAN. |
| N2 / N3 / N4 | SCTP `38412` / UDP `2152` / UDP `8805` | Interne entre gNB, AMF, UPF et SMF ; aucun port hôte publié. |
| DN Mini-5G | `172.30.12.10:8080` HTTP | Service interne N6 ; iPerf3 `5201–5205`; pas de port hôte publié. |
| Récepteur expérimental | `172.30.12.10:8090` HTTP | N6 seulement, démarré manuellement ; non publié sur l’hôte. |

Les valeurs de laboratoire sont PLMN `001/01`, TAC `1`, SST `1`, DNN `internet`, pool PDU `10.45.0.0/16`. Les profils d’abonné utilisent les IMSI de test `001010000000001`–`...003` par défaut (jusqu’à `...005`). Les clés USIM **K/OPc** des fichiers de configuration et les mots de passe par défaut sont réservés à ce laboratoire : ne les réutilise jamais et remplace-les avant tout usage hors lab. Considère toute clé publiée comme compromise ; aucun jeton `mini-5g/runtime/token` n’est fourni dans le dépôt.

## Contrôles et résultats réellement rapportés

Les contrôles locaux sans déploiement sont :

```bash
python3 mini-5g/tests/static_check.py
python3 mini-5g/tests/api_test.py
terraform -chdir=cran-iac fmt -check -recursive
terraform -chdir=cran-iac validate
terraform -chdir=mini-5g/fiveg/terraform fmt -check -recursive
terraform -chdir=mini-5g/fiveg/terraform validate
```

Résultats historiques consignés dans les travaux précédents (ils ne garantissent pas l’état présent) :

| Contrôle | Résultat observé | Limite/preuve |
|---|---|---|
| Préflight | PASS : SCTP inter-conteneurs, TUN + `NET_ADMIN`, bind UDP/2152 avec WSL2/Docker Linux. | Test antérieur du 24-12-2026 ; non relancé pendant la préparation de cette copie. |
| Tests statiques/API et supervision | PASS : jusqu’à 93 contrôles statiques, tests API/WebSocket avec fixtures, instantanés live à deux environnements puis Mini-5G seul. | Les tests API mono/multi-environnement sont des fixtures ; les instantanés live sont historiques. |
| Contrôles de la copie `cran-5g` | PASS le 27-12-2026 : 93 contrôles statiques, API/WebSocket, `terraform fmt -check` et `validate` pour les deux racines, syntaxe de 25 YAML, JSON du dashboard et Bash. | `validate` a utilisé les providers déjà en cache et un `TF_DATA_DIR` temporaire ; aucun téléchargement ni state n’a été utilisé. |
| NG Setup, inscription et sessions PDU | PASS après redémarrage autorisé du gNB/UE : association SCTP, NG Setup et sessions UE observés. | Ne prouve pas une disponibilité continue. |
| Ping et trafic N6 | Plusieurs essais antérieurs ont réussi ; un contrôle final a également relevé des pings UE en échec/RLF avant la récupération ultérieure. | L’état actuel doit être retesté ; les healthchecks seuls ne prouvent pas le trafic. |
| Relais CU→DN | PASS pour 16/16 identifiants corrélés ; captures simultanées antérieures comptant 160 paquets chacune en N3 et N6 ; test négatif UPF sans nouvelle livraison ; 15 réceptions observées après reprise UE1. | Essai ponctuel du 27-12-2026. Ses journaux et PCAP sont exclus de la copie publique par `.gitignore`; aucune capture d’écran n’est fournie. |
| CI et builds Docker | Non exécutés dans cette préparation. | Les workflows déplacés n’ont pas été lancés ; aucun build ou téléchargement lourd n’a été autorisé. |

Le workflow Mini-5G possède aussi un déclenchement manuel d’intégration qui active `sudo modprobe`, puis `terraform apply -auto-approve` et un `terraform destroy` final sur le runner GitHub. Il n’a pas été exécuté ici ; ne le lance pas sur un runner persistant ni contre un state contenant des ressources à conserver.

`node --check`, ShellCheck et `promtool check config` n’ont pas été exécutés pendant la préparation : les outils correspondants ne sont pas installés localement. Les workflows GitHub et les builds d’images restent également non vérifiés.

Le journal Mini-5G détaillé est `mini-5g/docs/VALIDATION.txt`; l’annexe PDF du TP est volontairement absente (autorisation de publication non confirmée). `docs/images/` est réservé aux captures choisies et nettoyées ; seules des images sans clés, jetons, données personnelles ou panneaux sensibles peuvent y être ajoutées.

## Arrêt, nettoyage et dépannage

Pour arrêter des conteneurs sans détruire leurs volumes ou leur state, identifie d’abord ceux que tu possèdes puis arrête-les individuellement, par exemple :

```bash
docker stop cran-ru-1 cran-ru-2 cran-ru-3 cran-du cran-cu cran-cadvisor cran-prometheus cran-grafana
docker ps --filter 'name=^/mini5g-' --format '{{.Names}}' | xargs -r docker stop
```

La seconde commande arrête tous les conteneurs `mini5g-*` actuellement en marche. Ne l’utilise que si tu confirmes qu’ils appartiennent à ce lab. Un arrêt ne supprime pas les volumes ; le volume MongoDB Mini-5G contient les profils. Aucun `terraform destroy`, `docker rm` ou effacement de volume n’est nécessaire pour un arrêt normal. Si tu choisis plus tard une destruction, sauvegarde les données, inspecte le plan de **la bonne racine** et confirme chaque suppression avant l’exécution.

- **Conflit de noms/réseaux :** vérifie `docker ps -a` et `docker network ls` avant le plan. Les deux racines C-RAN peuvent vouloir les noms `cran-*`; leurs states séparés ne les isolent pas. Les ports C-RAN `3000/9090` peuvent aussi entrer en conflit avec d’autres services.
- **Préflight SCTP/TUN en échec :** vérifie que le contexte Docker pointe vers un daemon Linux, `/dev/net/tun` et les capacités `NET_ADMIN`; ne modifie pas l’hôte à l’aveugle.
- **NG Setup/session absente :** consulte `docker logs mini5g-gnb`, `docker logs mini5g-amf`, `docker logs mini5g-ue-1`, puis l’association SCTP et les interfaces TUN. N’infère pas l’authentification ou le plan utilisateur d’un simple état `healthy`.
- **Ping N6 échoué :** vérifie l’adresse/route via `uesimtun0`, les logs gNB/UE, UPF `ogstun`, forwarding et captures N3/N6 pendant un trafic. Résultats précédents ont montré des RLF/contextes PDU absents ; leur cause n’est pas établie.
- **Relais sans message :** vérifie que `cran-cu` émet de nouvelles lignes contenant `[CU] Reçu :`, UE1 est inscrit avec `uesimtun0`, le récepteur écoute sur `172.30.12.10:8090` dans `mini5g-dn` et le trafic suit la route TUN. Le port 8090 n’est pas publié sur l’hôte.
- **Observer vide/périmé :** lance l’observer hôte, vérifie le daemon Docker et `/api/state`; un environnement arrêté peut naturellement n’avoir aucun conteneur en cours.
- **Plan Terraform inattendu :** n’applique rien ; confirme la racine `-chdir`, la variable (`ru_count` ou `ue_count`) et le propriétaire du state avant de continuer.

## Publication

La copie C-RAN utilisée ici est le commit local choisi `50f0136`, dont les fichiers applicatifs communs correspondent à la branche GitHub actuelle, mais dont les métadonnées et le README diffèrent. Le lien du projet C-RAN d’origine est indiqué plus haut. Le sujet PDF du TP et son résumé dérivé ont été exclus faute d’autorisation de republication. Ce projet est publié sous licence MIT ; les composants tiers téléchargés ou construits depuis leurs dépôts amont restent soumis à leurs propres licences.