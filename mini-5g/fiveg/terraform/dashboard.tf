resource "docker_container" "dashboard" {
  name    = "mini5g-dashboard"
  image   = docker_image.dashboard.image_id
  restart = "unless-stopped"
  labels {
    label = "lab.mini5g"
    value = "true"
  }
  networks_advanced {
    name         = docker_network.monitor.name
    ipv4_address = "172.30.13.13"
  }
  volumes {
    host_path      = "${local.root}/runtime"
    container_path = "/exchange"
    read_only      = false
  }
  ports {
    internal = 8000
    external = 8088
    ip       = "127.0.0.1"
  }
  healthcheck {
    test         = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000/health\")"]
    interval     = "5s"
    timeout      = "4s"
    retries      = 25
    start_period = "10s"
  }
}
