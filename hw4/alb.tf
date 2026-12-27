resource "yandex_alb_target_group" "web" {
  name = "hw4-targets"
  dynamic "target" {
    for_each = local.backends
    content {
      subnet_id  = yandex_compute_instance.vm[target.value].network_interface[0].subnet_id
      ip_address = yandex_compute_instance.vm[target.value].network_interface[0].ip_address
    }
  }
}

resource "yandex_alb_backend_group" "web" {
  name = "hw4-backends"
  http_backend {
    name             = "http"
    port             = 8080
    weight           = 1
    target_group_ids = [yandex_alb_target_group.web.id]
    load_balancing_config {
      mode            = "ROUND_ROBIN"
      panic_threshold = 0
    }
    healthcheck {
      interval            = "5s"
      timeout             = "2s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      healthcheck_port    = 8080
      http_healthcheck {
        path = "/healthz"
      }
    }
  }
}

resource "yandex_alb_http_router" "web" {
  name = "hw4-router"
}

resource "yandex_alb_virtual_host" "web" {
  name           = "hw4-host"
  http_router_id = yandex_alb_http_router.web.id
  authority      = ["*"]
  route {
    name = "hw4-default"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web.id
      }
    }
  }
}

resource "yandex_alb_load_balancer" "web" {
  name               = "hw4-alb"
  network_id         = yandex_vpc_network.hw.id
  security_group_ids = [yandex_vpc_security_group.alb.id]
  depends_on         = [yandex_alb_virtual_host.web]
  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.hw.id
    }
  }
  listener {
    name = "http"
    endpoint {
      ports = [80]
      address {
        external_ipv4_address {}
      }
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.web.id
      }
    }
  }
}
