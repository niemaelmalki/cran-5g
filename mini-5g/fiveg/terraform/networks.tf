resource "docker_network" "core" {
  name     = "mini5g-core"
  driver   = "bridge"
  internal = true
  ipam_config {
    subnet  = "172.30.10.0/24"
    gateway = "172.30.10.1"
  }
}

resource "docker_network" "ran" {
  name     = "mini5g-ran"
  driver   = "bridge"
  internal = true
  ipam_config {
    subnet  = "172.30.11.0/24"
    gateway = "172.30.11.1"
  }
}

resource "docker_network" "n6" {
  name     = "mini5g-n6"
  driver   = "bridge"
  internal = true
  ipam_config {
    subnet  = "172.30.12.0/24"
    gateway = "172.30.12.1"
  }
}

resource "docker_network" "monitor" {
  name     = "mini5g-monitor"
  driver   = "bridge"
  internal = false
  ipam_config {
    subnet  = "172.30.13.0/24"
    gateway = "172.30.13.1"
  }
}
