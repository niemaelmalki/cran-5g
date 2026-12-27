resource "docker_container" "gnb" {
  name    = "mini5g-gnb"
  image   = docker_image.ran.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["gnb"]
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.30"
  }
  networks_advanced {
    name         = docker_network.ran.name
    ipv4_address = "172.30.11.10"
  }
  volumes {
    host_path      = "${local.cfg}/ueransim"
    container_path = "/config"
    read_only      = true
  }
  depends_on = [terraform_data.core_ready]
  healthcheck {
    test         = ["CMD-SHELL", "ss -an -A sctp | grep -q ESTAB"]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
}

resource "docker_container" "dn" {
  name    = "mini5g-dn"
  image   = docker_image.dn.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.n6.name
    ipv4_address = "172.30.12.10"
  }
  healthcheck {
    test         = ["CMD-SHELL", "ss -ltn | grep -q \":8080\""]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
}

resource "terraform_data" "gnb_ready" {
  triggers_replace = [docker_container.gnb.id, terraform_data.core_ready.id]
  provisioner "local-exec" {
    command = "bash '${local.root}/fiveg/scripts/wait-ready.sh' gnb"
  }
}
