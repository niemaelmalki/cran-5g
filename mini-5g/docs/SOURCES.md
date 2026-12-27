# Références officielles consultées le 22 décembre 2026
- PDF fourni : TP_CRAN_Terraform_DevOps_Cloud(2).pdf, 16 p., Niema, 26/11/2026.
- Open5GS : https://open5gs.org/open5gs/docs/guide/02-building-open5gs-from-sources/
- Open5GS Quickstart : https://open5gs.org/open5gs/docs/guide/01-quickstart/
- Versions : https://github.com/open5gs/open5gs/releases
- Schémas/configuration de référence : https://github.com/open5gs/open5gs/tree/main/configs/open5gs ; script upstream https://github.com/open5gs/open5gs/blob/main/misc/db/open5gs-dbctl
- UERANSIM : https://github.com/aligungr/UERANSIM/releases ; https://github.com/aligungr/UERANSIM/wiki/Installation ; https://github.com/aligungr/UERANSIM/wiki/Configuration ; https://github.com/aligungr/UERANSIM/wiki/Usage
- WSL : https://learn.microsoft.com/fr-fr/windows/wsl/install ; https://docs.docker.com/desktop/features/wsl/
- Provider : https://registry.terraform.io/providers/kreuzwerker/docker/4.2.0/docs/resources/image ; https://registry.terraform.io/providers/kreuzwerker/docker/latest/docs/resources/container
- srsRAN : https://docs.srsran.com/projects/project/en/latest/tutorials/source/srsUE/source/index.html ; https://docs.srsran.com/projects/project/en/latest/knowledge_base/source/gnb_components/source/index.html
- Documentation complémentaire pour les essais : https://prometheus.io/docs/prometheus/latest/configuration/configuration/ ; https://grafana.com/docs/grafana/latest/administration/provisioning/ ; https://www.wireshark.org/docs/dfref/ ; https://iperf.fr/
- cAdvisor v0.54.1 : https://github.com/google/cadvisor/releases/tag/v0.54.1 ; panne GetStats v0.54.0 observée : https://github.com/google/cadvisor/issues/3758
Les tags Open5GS v2.7.6 et UERANSIM v3.2.8 ont été identifiés dans leurs pages de releases. Les fichiers des tags exacts n'étaient pas accessibles directement lors de la rédaction. Les modèles officiels de la release sont donc récupérés pendant la construction, puis adaptés par render.py. La compatibilité complète de ces versions, les téléchargements, la compilation, le provider et les images restent à tester sur Linux. Les autres URL complémentaires sont données pour consultation, sans prétendre avoir exécuté leurs procédures.
