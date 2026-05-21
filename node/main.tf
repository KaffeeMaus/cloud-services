# ./node/main.tf
# Terraform Datei zur Erstellung der OpenStack Ressourcen für eine Node (Control oder Worker) im Kubernetes Cluster

# Definiert den OpenStack provider
terraform {
  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = ">= 3.4.0"
    }
  }
}


# Erstellet einen Port mit allowed_address_pairs, damit die Node Pakete für die VIP empfangen kann
resource "openstack_networking_port_v2" "node_port" {
  name               = "${var.name}-port"
  network_id         = var.network_id
  security_group_ids = var.security_groups

  fixed_ip {
    subnet_id = var.subnet_id
  }

  # Erlaubt dem Port, Pakete für die VIP zu empfangen (nur für Server)
  dynamic "allowed_address_pairs" {
    for_each = var.is_server ? [var.internal_vip] : []
    content {
      ip_address = allowed_address_pairs.value
    }
  }
}

# Erstelle die Node Instanz (Control oder Worker)
resource "openstack_compute_instance_v2" "node_instance" {
  name        = var.name
  image_name  = var.image_name
  flavor_name = var.flavor_name
  key_pair    = var.key_pair

  network {
    port = openstack_networking_port_v2.node_port.id
  }

  user_data = var.user_data
}
