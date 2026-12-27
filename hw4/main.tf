terraform {
  required_version = ">= 1.5, < 2.0"
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "= 0.145.0"
    }
  }
}

provider "yandex" {
  zone = var.zone
}

variable "zone" {
  type    = string
  default = "ru-central1-a"
}

variable "admin_cidr" {
  description = "Публичный IPv4 компьютера, с которого выполняется SSH, в формате x.x.x.x/32."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Укажите один IPv4-адрес с маской /32."
  }
}

variable "verification_lb_ipv4" {
  type        = string
  default     = null
  description = "Публичный IPv4 созданного ALB для проверки через hw4-probe."
}

variable "ssh_public_key_path" {
  type        = string
  description = "Путь к открытому ключу OpenSSH (.pub)."
}

locals {
  cidr     = "10.44.0.0/24"
  backends = toset(["vm-1", "vm-2"])
}

resource "yandex_vpc_network" "hw" {
  name = "hw4-network"
}

resource "yandex_vpc_subnet" "hw" {
  name           = "hw4-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.hw.id
  v4_cidr_blocks = [local.cidr]
}

resource "yandex_vpc_subnet" "second" {
  name           = "hw4-subnet-d"
  zone           = "ru-central1-d"
  network_id     = yandex_vpc_network.hw.id
  v4_cidr_blocks = ["10.44.1.0/24"]
}

data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}

resource "yandex_vpc_security_group" "alb" {
  name       = "hw4-alb-sg"
  network_id = yandex_vpc_network.hw.id
  ingress {
    description    = "Public HTTP"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description       = "Platform checks of ALB nodes"
    protocol          = "TCP"
    port              = 30080
    predefined_target = "loadbalancer_healthchecks"
  }
  egress {
    description    = "Requests and HTTP health checks to backends"
    protocol       = "TCP"
    port           = 8080
    v4_cidr_blocks = [local.cidr, yandex_vpc_subnet.second.v4_cidr_blocks[0]]
  }
}

resource "yandex_vpc_security_group" "probe" {
  name       = "hw4-probe-sg"
  network_id = yandex_vpc_network.hw.id
  ingress {
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [var.admin_cidr]
  }
  dynamic "egress" {
    for_each = var.verification_lb_ipv4 == null ? [] : [var.verification_lb_ipv4]
    content {
      description    = "HW4 verification via public ALB"
      protocol       = "TCP"
      port           = 80
      v4_cidr_blocks = ["${egress.value}/32"]
    }
  }
  egress {
    description    = "SSH to backends"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [local.cidr, yandex_vpc_subnet.second.v4_cidr_blocks[0]]
  }
  egress {
    description    = "Permit the direct test on the sending side"
    protocol       = "TCP"
    port           = 8080
    v4_cidr_blocks = [local.cidr, yandex_vpc_subnet.second.v4_cidr_blocks[0]]
  }
}

resource "yandex_vpc_security_group" "backend" {
  name       = "hw4-backend-sg"
  network_id = yandex_vpc_network.hw.id
  ingress {
    protocol          = "TCP"
    port              = 8080
    security_group_id = yandex_vpc_security_group.alb.id
  }
  ingress {
    protocol          = "TCP"
    port              = 22
    security_group_id = yandex_vpc_security_group.probe.id
  }
}

resource "yandex_compute_instance" "vm" {
  for_each    = setunion(local.backends, toset(["probe"]))
  name        = "hw4-${each.key}"
  hostname    = "hw4-${each.key}"
  zone        = each.key == "vm-2" ? yandex_vpc_subnet.second.zone : var.zone
  platform_id = "standard-v3"
  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }
  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = each.key == "probe" ? "network-ssd" : "network-hdd"
      size     = each.key == "vm-1" ? 15 : 10
    }
  }
  network_interface {
    subnet_id          = each.key == "vm-2" ? yandex_vpc_subnet.second.id : yandex_vpc_subnet.hw.id
    nat                = each.key == "probe"
    security_group_ids = [each.key == "probe" ? yandex_vpc_security_group.probe.id : yandex_vpc_security_group.backend.id]
  }
  metadata = {
    user-data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
      name       = each.key
      public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
    })
  }
}
