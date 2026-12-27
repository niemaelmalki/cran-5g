resource "docker_container" "ue" {
  count   = var.ue_count
  name    = "mini5g-ue-${count.index + 1}"
  image   = docker_image.ran.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  command = ["ue", format("ue%d.yaml", count.index + 1)]
  networks_advanced {
    name         = docker_network.ran.name
    ipv4_address = format("172.30.11.%d", count.index + 20)
  }
  volumes {
    host_path      = "${local.cfg}/ueransim"
    container_path = "/config"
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
  depends_on = [terraform_data.gnb_ready, terraform_data.subscribers, docker_container.dn]
  healthcheck {
    test         = ["CMD-SHELL", "ip -o -4 addr show | grep -q uesimtun"]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
  memory      = 256
  memory_swap = 512
}
