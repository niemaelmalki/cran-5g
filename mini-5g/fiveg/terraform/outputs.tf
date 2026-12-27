output "ue_names" {
  value = docker_container.ue[*].name
}
output "webui" {
  value = "http://localhost:9999"
}
output "grafana" {
  value = "http://localhost:3001"
}
output "prometheus" {
  value = "http://localhost:9091"
}
output "network_view" {
  value = "http://localhost:8088"
}
