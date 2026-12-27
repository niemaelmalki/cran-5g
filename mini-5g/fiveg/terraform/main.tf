resource "docker_image" "mongo" {
  name         = "mongo:7.0.16"
  keep_locally = true
}

resource "docker_image" "cadvisor" {
  name         = "ghcr.io/google/cadvisor:0.54.1"
  keep_locally = true
}

resource "docker_image" "prometheus" {
  name         = "prom/prometheus:v2.53.0"
  keep_locally = true
}

resource "docker_image" "grafana" {
  name         = "grafana/grafana:11.1.0"
  keep_locally = true
}

resource "docker_image" "core" {
  name         = "mini5g-core:1.0"
  keep_locally = true
  build {
    context = "${local.root}/fiveg/docker/core"
  }
  triggers = {
    content = sha256(join("", [for f in sort(tolist(fileset("${local.root}/fiveg/docker/core", "**"))) : filesha256("${local.root}/fiveg/docker/core/${f}")]))
  }
}

resource "docker_image" "ran" {
  name         = "mini5g-ran:1.0"
  keep_locally = true
  build {
    context = "${local.root}/fiveg/docker/ran"
  }
  timeouts {
    create = "60m"
  }
  triggers = {
    content = sha256(join("", [for f in sort(tolist(fileset("${local.root}/fiveg/docker/ran", "**"))) : filesha256("${local.root}/fiveg/docker/ran/${f}")]))
  }
}

resource "docker_image" "webui" {
  name         = "mini5g-webui:1.0"
  keep_locally = true
  build {
    context = "${local.root}/fiveg/docker/webui"
  }
  triggers = {
    content = sha256(join("", [for f in sort(tolist(fileset("${local.root}/fiveg/docker/webui", "**"))) : filesha256("${local.root}/fiveg/docker/webui/${f}")]))
  }
}

resource "docker_image" "dn" {
  name         = "mini5g-dn:1.0"
  keep_locally = true
  build {
    context = "${local.root}/fiveg/docker/dn"
  }
  triggers = {
    content = sha256(join("", [for f in sort(tolist(fileset("${local.root}/fiveg/docker/dn", "**"))) : filesha256("${local.root}/fiveg/docker/dn/${f}")]))
  }
}

resource "docker_image" "dashboard" {
  name         = "mini5g-dashboard:1.0"
  keep_locally = true
  build {
    context = "${local.root}/fiveg/docker/dashboard"
  }
  triggers = {
    content = sha256(join("", [for f in sort(tolist(fileset("${local.root}/fiveg/docker/dashboard", "**"))) : filesha256("${local.root}/fiveg/docker/dashboard/${f}")]))
  }
}
