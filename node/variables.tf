# ./node/variables.tf
# Definiert Variablen, Typen und Default Werte die in der ./node/main.tf Datei für die Nodes verwendet werden

# Allgemeine Variablen für die Node Ressourcen
variable "name" {
  type = string
}

variable "image_name" {
  type = string
}

variable "flavor_name" {
  type = string
}

variable "key_pair" {
  type = string
}

variable "network_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_groups" {
  type = list(string)
}

variable "user_data" {
  type = string
}


# Variable für die interne VIP-Adresse für kube-vip
variable "internal_vip" {
  type = string
}


# Variable um zu definieren ob es sich um eine Control Node (Server) oder Worker Node handelt
variable "is_server" {
  type    = bool
  default = false
}
