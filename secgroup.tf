# secgroup.tf
# Security Group und Regeln für das Kubernetes Cluster
# Definiert welche Ports für eingehenden Traffic geöffnet sind

# Security Group für alle Kubernetes Nodes
resource "openstack_networking_secgroup_v2" "k8s_secgroup" {
  name        = "k8s-secgroup"
  description = "Kubernetes cluster rules"
}

# SSH Zugang (Port 22)
resource "openstack_networking_secgroup_rule_v2" "ssh" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# HTTP (Port 80)
resource "openstack_networking_secgroup_rule_v2" "http" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 80
  port_range_max    = 80
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# Kubernetes API Server (Port 6443)
# Hauptzugang für kubectl und andere Kubernetes-Clients
# Extern erreichbar über die Floating IP
resource "openstack_networking_secgroup_rule_v2" "k8s_api" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 6443
  port_range_max    = 6443
  remote_ip_prefix  = "0.0.0.0/0" # Von überall erreichbar
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# RKE2 Supervisor API (Port 9345)
# Wird für den Node-Join verwendet -> neue Nodes registrieren sich hier beim Master
# Nur intern erreichbar (zwischen den Cluster-Nodes)
resource "openstack_networking_secgroup_rule_v2" "rke2_supervisor" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 9345
  port_range_max    = 9345
  remote_ip_prefix  = var.subnet_cidr # Nur internes Subnetz
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# etcd Client und Peer Ports (Port 2379-2380)
# 2379: etcd Client-Kommunikation (API-Server -> etcd)
# 2380: etcd Peer-Kommunikation (etcd Cluster-Replikation zwischen Control Nodes)
# Kritisch für HA -> ohne diese Ports können Control Nodes nicht clustern
resource "openstack_networking_secgroup_rule_v2" "etcd" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 2379
  port_range_max    = 2380
  remote_ip_prefix  = var.subnet_cidr # Nur internes Subnetz
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# Kubelet API (Port 10250)
# API-Server kommuniziert mit Kubelets auf allen Nodes
# Benötigt für: kubectl logs, kubectl exec, Metrics
resource "openstack_networking_secgroup_rule_v2" "kubelet" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 10250
  port_range_max    = 10250
  remote_ip_prefix  = var.subnet_cidr # Nur internes Subnetz
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# Flannel VXLAN (Port 8472 UDP)
# Container Network Interface (CNI) -> Pod-zu-Pod Kommunikation
# Flannel kapselt Pod-Traffic in VXLAN-Pakete zwischen Nodes
resource "openstack_networking_secgroup_rule_v2" "flannel_vxlan" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "udp"
  port_range_min    = 8472
  port_range_max    = 8472
  remote_ip_prefix  = var.subnet_cidr # Nur internes Subnetz
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}

# NodePort Range (Port 30000-32767)
# Kubernetes Services vom Typ NodePort nutzen diese Ports
# Für externen Zugang zu Anwendungen wie Rocket.Chat
resource "openstack_networking_secgroup_rule_v2" "nodeport" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 30000
  port_range_max    = 32767
  remote_ip_prefix  = "0.0.0.0/0"  # Von überall erreichbar
  security_group_id = openstack_networking_secgroup_v2.k8s_secgroup.id
}