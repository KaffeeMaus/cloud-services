# variables.tf
# Definiert Variablen, Typen und Default Werte die in der Haupt Terraform Datei main.tf verwendet werden

# Variablen für die Cloud Umgebung
variable "auth_url" {
  type = string
}

variable "tenant" {
  type = string
}

variable "region" {
  type = string
}

variable "username" {
  type = string
}

variable "password" {
  type = string
  sensitive = true
}

variable "router" {
  type = string
}

variable "dns_servers" {
  type = list(string)
}

variable "pubnet_name" {
  type = string
}

variable "cacert_file" {
  type = string
}


# Variablen für die Spezifikation der Control und Worker Nodes
variable "flavor_control" {
  type = string
  default = "m1.medium"
}
variable "flavor_worker" {
  type = string
  default = "m1.medium"
}
variable "image_name" {
  type = string
  default = "ubuntu-22.04-jammy-server-cloud-image-amd64"
}


# Variable die das Subnetz in cidr Notation definiert
# cidr: Classless Inter-Domain Routing -> Schreibweise für IP Adressbereich mit Subnetzmaske als Präfix
variable "subnet_cidr" {
  type = string
  default = "192.168.64.0/24"
}

# Variable die die Adresse und das Interface für die virtuelle IP (VIP) definiert -> wird von kube-vip (Hochverfügbarkeit) verwendet
# Die interne VIP Adresse für kube-vip, wenn default null ist, wird automatisch die 4. IP aus dem Subnetz verwendet (ist in main.tf so definiert)
variable "vip_address" {
  type = string
  default = null
}

# Das Netzwerk-Interface für die VIP für kube-vip, Standard ist "ens3" für OpenStack Ubuntu Images
variable "vip_interface" {
  type = string
  default = "ens3"
  description = "Netzwerk-Interface für kube-vip"
}
