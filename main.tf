# main.tf
# Haupt Terraform Datei zur Erstellung der OpenStack Ressourcen und der Control und Worker Nodes für das Kubernetes Cluster
# Nutzt das Modul ./node für die Nodes

# Definiert GitLab als Remote Backend und den OpenStack provider
terraform {
  backend "http" {}
  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = ">= 3.4.0"
    }
  }
}


# Konfiguriert den Openstack provider
provider "openstack" {
  auth_url    = var.auth_url
  tenant_name = var.tenant
  user_name   = var.username
  password    = var.password
  region      = var.region
  cacert_file = var.cacert_file
}


variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_cloudservices.pub" # Lokal-Fallback
}

resource "openstack_compute_keypair_v2" "k8s_keypair" {
  name       = "k8s_keypair"
  # Nutzt die Variable, die wir übergeben
  public_key = file(var.ssh_public_key_path)
}


# Netzwerk für das Kubernetes Cluster
resource "openstack_networking_network_v2" "k8s_network" {
  name           = "k8s-network"
  admin_state_up = true
}


# Subnetz für das Kubernetes Cluster, nutzt die Variable subnet_cidr aus variables.tf
resource "openstack_networking_subnet_v2" "k8s_subnet" {
  name            = "k8s-subnet"
  network_id      = openstack_networking_network_v2.k8s_network.id
  cidr            = var.subnet_cidr
  ip_version      = 4
  dns_nameservers = var.dns_servers
}


# Lokale Variable für die interne VIP Adresse für kube-vip -> wenn vip_address in variables.tf null ist, wird die 4 IP aus dem Subnetz verwendet
locals {
  internal_vip = var.vip_address != null ? var.vip_address : cidrhost(var.subnet_cidr, 4)
}


# Erzeuge einen deaktiviertne dummy Port um die interne vip Adresse zu reservieren
resource "openstack_networking_port_v2" "vip_port" {
  name               = "k8s-vip-port"
  network_id         = openstack_networking_network_v2.k8s_network.id
  security_group_ids = [openstack_networking_secgroup_v2.k8s_secgroup.id]
  admin_state_up     = false # Deaktiviert, da nur zur Reservierung der IP benötigt und kein traffic darüber laufen soll

  # Adresse wird reserviert, damit kube-vip die IP nutzen kann und sie nicht an einen anderen node vergeben wird
  fixed_ip {
    subnet_id  = openstack_networking_subnet_v2.k8s_subnet.id
    ip_address = local.internal_vip
  }
}


# Holt eine Floating IP aus dem öffentlichen Netzwerk Pool
resource "openstack_networking_floatingip_v2" "vip" {
  pool        = var.pubnet_name
  description = "Floating IP für ${var.username}-k8s-vip"
}


# Mappt die Floating IP auf den deaktivierten dummy Port um externen Zugang zum Kubernetes Cluster zu ermöglichen
resource "openstack_networking_floatingip_associate_v2" "vip" {
  floating_ip = openstack_networking_floatingip_v2.vip.address
  port_id     = openstack_networking_port_v2.vip_port.id

  # Muss warten bis Router-Interface existiert, sonst ist das Subnetz nicht erreichbar
  depends_on = [openstack_networking_router_interface_v2.router_interface]
}


# Generiert ein Token für die RKE2 Cluster Registrierung, welcher dann von den Nodes genutzt wird
resource "random_string" "rke2_token" {
  length  = 64
  special = false
}


# Router Interface um das Subnetz mit dem Router zu verbinden
data "openstack_networking_router_v2" "k8s_router" {
  name = var.router
}
resource "openstack_networking_router_interface_v2" "router_interface" {
  router_id = data.openstack_networking_router_v2.k8s_router.id
  subnet_id = openstack_networking_subnet_v2.k8s_subnet.id
}


# Erstelle die Control Nodes aus dem Modul ./node
module "control_nodes" {
  source = "./node"
  count  = 3

  name            = "k8s-control-node-${count.index + 1}"
  image_name      = var.image_name
  flavor_name     = var.flavor_control
  key_pair        = openstack_compute_keypair_v2.k8s_keypair.name
  network_id      = openstack_networking_network_v2.k8s_network.id
  subnet_id       = openstack_networking_subnet_v2.k8s_subnet.id
  security_groups = [openstack_networking_secgroup_v2.k8s_secgroup.id]
  internal_vip    = local.internal_vip
  is_server       = true

  user_data = templatefile("./cloud-init/control-cloud-init.yaml", {
    hostname      = "k8s-control-node-${count.index + 1}"
    internal_vip  = local.internal_vip
    floating_ip   = openstack_networking_floatingip_v2.vip.address
    vip_interface = var.vip_interface
    rke2_token    = random_string.rke2_token.result
    is_bootstrap  = count.index == 0 # Erster node ist Bootstrap -> also Ersteller des Clusters und auch Master, solange er nicht ausfällt
  })
}

# Erstelle die Worker Nodes aus dem Modul ./node
module "worker_nodes" {
  source = "./node"
  count  = 3

  name            = "k8s-worker-node-${count.index + 1}"
  image_name      = var.image_name
  flavor_name     = var.flavor_worker
  key_pair        = openstack_compute_keypair_v2.k8s_keypair.name
  network_id      = openstack_networking_network_v2.k8s_network.id
  subnet_id       = openstack_networking_subnet_v2.k8s_subnet.id
  security_groups = [openstack_networking_secgroup_v2.k8s_secgroup.id]
  internal_vip    = local.internal_vip
  is_server       = false

  user_data = templatefile("./cloud-init/worker-cloud-init.yaml", {
    hostname     = "k8s-worker-node-${count.index + 1}"
    internal_vip = local.internal_vip
    rke2_token   = random_string.rke2_token.result
  })

  depends_on = [module.control_nodes]
}
