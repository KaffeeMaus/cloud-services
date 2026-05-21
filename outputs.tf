# outputs.tf
# Definiert die Ausgaben nach terraform apply

# Floating IP für externen Zugang zum Kubernetes Cluster
output "vip_floating_ip" {
  value = openstack_networking_floatingip_v2.vip.address
}

# Interne VIP Adresse die von kube-vip verwendet wird
output "internal_vip" {
  value = local.internal_vip
}
