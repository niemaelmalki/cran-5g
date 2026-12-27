resource "docker_volume" "mongo_data" {
  name = "mini5g-mongo_data"
}

resource "docker_container" "mongo" {
  name    = "mini5g-mongo"
  image   = docker_image.mongo.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.5"
  }
  volumes {
    volume_name    = docker_volume.mongo_data.name
    container_path = "/data/db"
    read_only      = false
  }
  volumes {
    host_path      = "${local.root}/fiveg/subscribers"
    container_path = "/seed"
    read_only      = true
  }
  healthcheck {
    test         = ["CMD", "mongosh", "--quiet", "--eval", "db.adminCommand({ping:1}).ok"]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
}

resource "docker_container" "nrf" {
  name    = "mini5g-nrf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["nrf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.10"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "scp" {
  name    = "mini5g-scp"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["scp"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.11"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "amf" {
  name    = "mini5g-amf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["amf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.12"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\" && ss -Hln -A sctp | grep -q \":38412\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "smf" {
  name    = "mini5g-smf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["smf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.13"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf, docker_container.upf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "upf" {
  name    = "mini5g-upf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["upf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.14"
  }
  networks_advanced {
    name         = docker_network.n6.name
    ipv4_address = "172.30.12.14"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  capabilities {
    add = ["CAP_NET_ADMIN"]
  }
  devices {
    host_path      = "/dev/net/tun"
    container_path = "/dev/net/tun"
    permissions    = "rwm"
  }
  sysctls = {
    "net.ipv4.ip_forward" = "1"
  }
  healthcheck {
    test         = ["CMD-SHELL", "ip link show ogstun && ss -lun | grep -q \":2152\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "ausf" {
  name    = "mini5g-ausf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["ausf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.15"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "udm" {
  name    = "mini5g-udm"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["udm"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.16"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "udr" {
  name    = "mini5g-udr"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["udr"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.17"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.mongo, docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "pcf" {
  name    = "mini5g-pcf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["pcf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.18"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.mongo, docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "nssf" {
  name    = "mini5g-nssf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["nssf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.19"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "bsf" {
  name    = "mini5g-bsf"
  image   = docker_image.core.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["bsf"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.20"
  }
  volumes {
    host_path      = "${local.cfg}/open5gs"
    container_path = "/lab-config"
    read_only      = true
  }
  depends_on = [docker_container.nrf]
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":7777\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 384
  memory_swap = 768
}

resource "docker_container" "webui" {
  name    = "mini5g-webui"
  image   = docker_image.webui.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.40"
  }
  networks_advanced {
    name         = docker_network.monitor.name
    ipv4_address = "172.30.13.14"
  }
  ports {
    internal = 9999
    external = 9999
    ip       = "127.0.0.1"
  }
  depends_on = [docker_container.mongo]
}

resource "terraform_data" "subscribers" {
  triggers_replace = [var.ue_count, docker_container.mongo.id, filesha256("${local.root}/fiveg/subscribers/seed.js")]
  provisioner "local-exec" {
    command = "bash '${local.root}/fiveg/scripts/seed.sh' ${var.ue_count}"
  }
}

resource "terraform_data" "core_ready" {
  triggers_replace = [for c in [docker_container.nrf, docker_container.amf, docker_container.smf, docker_container.upf, docker_container.ausf, docker_container.udm, docker_container.udr, docker_container.pcf, docker_container.nssf, docker_container.bsf, docker_container.scp] : c.id]
  provisioner "local-exec" {
    command = "bash '${local.root}/fiveg/scripts/wait-ready.sh' core"
  }
}
