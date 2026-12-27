resource "docker_container" "cadvisor" {
  name    = "mini5g-cadvisor"
  image   = docker_image.cadvisor.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.monitor.name
    ipv4_address = "172.30.13.10"
  }
  volumes {
    host_path      = "/"
    container_path = "/rootfs"
    read_only      = true
  }
  volumes {
    host_path      = "/var/run"
    container_path = "/var/run"
    read_only      = true
  }
  volumes {
    host_path      = "/sys"
    container_path = "/sys"
    read_only      = true
  }
  volumes {
    host_path      = "/var/lib/docker"
    container_path = "/var/lib/docker"
    read_only      = true
  }
  privileged = true
}

resource "docker_volume" "prom_data" {
  name = "mini5g-prom_data"
}

resource "docker_volume" "grafana_data" {
  name = "mini5g-grafana_data"
}

resource "docker_container" "prometheus" {
  name    = "mini5g-prometheus"
  image   = docker_image.prometheus.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.monitor.name
    ipv4_address = "172.30.13.11"
  }
  networks_advanced {
    name         = docker_network.core.name
    ipv4_address = "172.30.10.41"
  }
  volumes {
    host_path      = "${local.root}/monitoring/prometheus.yml"
    container_path = "/etc/prometheus/prometheus.yml"
    read_only      = true
  }
  volumes {
    host_path      = "${local.root}/monitoring/alerts.yml"
    container_path = "/etc/prometheus/alerts.yml"
    read_only      = true
  }
  volumes {
    volume_name    = docker_volume.prom_data.name
    container_path = "/prometheus"
    read_only      = false
  }
  ports {
    internal = 9090
    external = 9091
    ip       = "127.0.0.1"
  }
  depends_on = [docker_container.cadvisor]
}

resource "docker_container" "grafana" {
  name    = "mini5g-grafana"
  image   = docker_image.grafana.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.monitor.name
    ipv4_address = "172.30.13.12"
  }
  volumes {
    host_path      = "${local.root}/monitoring/grafana"
    container_path = "/etc/grafana/provisioning"
    read_only      = true
  }
  volumes {
    host_path      = "${local.root}/monitoring/dashboards"
    container_path = "/var/lib/grafana/dashboards"
    read_only      = true
  }
  volumes {
    volume_name    = docker_volume.grafana_data.name
    container_path = "/var/lib/grafana"
    read_only      = false
  }
  ports {
    internal = 3000
    external = 3001
    ip       = "127.0.0.1"
  }
  depends_on = [docker_container.prometheus]
}
