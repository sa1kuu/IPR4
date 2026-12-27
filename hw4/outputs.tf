output "lb_ip" {
  value = yandex_alb_load_balancer.web.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}
output "probe_ip" {
  value = yandex_compute_instance.vm["probe"].network_interface[0].nat_ip_address
}
output "vm1_ip" {
  value = yandex_compute_instance.vm["vm-1"].network_interface[0].ip_address
}
output "vm2_ip" {
  value = yandex_compute_instance.vm["vm-2"].network_interface[0].ip_address
}
