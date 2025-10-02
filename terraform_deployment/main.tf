# Define CloudComp group number
variable "group_number" {
  type    = string
  default = "34"
}

# Define how many instances to create (rapid elasticity)
variable "instance_count" {
  type        = number
  default     = 2
  description = "Number of app instances to deploy. Change to scale: 3, 5, 7, etc."
}

locals {
  auth_url      = "https://10.32.4.29:5000/v3"
  user_name     = "CloudComp${var.group_number}"
  user_password = "demo"
  tenant_name   = "CloudComp${var.group_number}"
  router_name   = "CloudComp${var.group_number}-router"
  image_name    = "ubuntu-22.04-jammy-server-cloud-image-amd64"
  flavor_name   = "m1.small"
  region_name   = "RegionOne"
  dns_nameservers = [ "10.33.16.100" ]
}

terraform {
  required_version = ">= 0.14.0"
  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = ">= 2.0.0"
    }
  }
}

provider "openstack" {
  user_name   = local.user_name
  tenant_name = local.tenant_name
  password    = local.user_password
  auth_url    = local.auth_url
  region      = local.region_name
  insecure    = true
}

###########################################################################
# create keypair
###########################################################################
resource "openstack_compute_keypair_v2" "terraform-keypair" {
  name       = "my-terraform-pubkey"
  public_key = file("~/.ssh/id_rsa.pub")  # Replace with your actual public key
}

###########################################################################
# create security group
###########################################################################
resource "openstack_networking_secgroup_v2" "terraform-secgroup" {
  name        = "my-terraform-secgroup"
  description = "for terraform instances"
}

resource "openstack_networking_secgroup_rule_v2" "terraform-secgroup-rule-http" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 80
  port_range_max    = 80
  security_group_id = openstack_networking_secgroup_v2.terraform-secgroup.id
}

resource "openstack_networking_secgroup_rule_v2" "terraform-secgroup-rule-ssh" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  security_group_id = openstack_networking_secgroup_v2.terraform-secgroup.id
}

###########################################################################
# create network and subnet
###########################################################################
resource "openstack_networking_network_v2" "terraform-network-1" {
  name           = "my-terraform-network-1"
  admin_state_up = true
}

resource "openstack_networking_subnet_v2" "terraform-subnet-1" {
  name            = "my-terraform-subnet-1"
  network_id      = openstack_networking_network_v2.terraform-network-1.id
  cidr            = "192.168.255.0/24"
  dns_nameservers = local.dns_nameservers
  ip_version      = 4
}

data "openstack_networking_router_v2" "router-1" {
  name = local.router_name
}

resource "openstack_networking_router_interface_v2" "router_interface_1" {
  router_id = data.openstack_networking_router_v2.router-1.id
  subnet_id = openstack_networking_subnet_v2.terraform-subnet-1.id
}

###########################################################################
# create instances
###########################################################################
resource "openstack_compute_instance_v2" "terraform-instance" {
  count             = var.instance_count
  name              = "my-terraform-instance-${count.index + 1}"
  image_name        = local.image_name
  flavor_name       = local.flavor_name
  key_pair          = openstack_compute_keypair_v2.terraform-keypair.name
  security_groups   = [openstack_networking_secgroup_v2.terraform-secgroup.name]

  depends_on = [openstack_networking_subnet_v2.terraform-subnet-1]

  network {
    uuid = openstack_networking_network_v2.terraform-network-1.id
  }

 user_data = <<-EOF
              #!/bin/bash
              exec > /var/log/user-data.log 2>&1
              set -x

              apt update -y
              apt install -y python3-pip python3-flask python3-gunicorn git gunicorn

              cd /home/ubuntu

              git clone https://github.com/shankar-01/Number_Detector_CC.git
              cd Number_Detector_CC
              pip3 install -r requirements.txt
              # Create .env file using echo
              echo "<KEYID>" >> .env
              echo "<Secret Access>" >> .env
              echo "<Region>>" >> .env
              gunicorn app:app --bind 0.0.0.0:80

            EOF

}


###########################################################################
# Load Balancer setup
###########################################################################
resource "openstack_lb_loadbalancer_v2" "lb_1" {
  vip_subnet_id = openstack_networking_subnet_v2.terraform-subnet-1.id
}

resource "openstack_lb_listener_v2" "listener_1" {
  protocol         = "HTTP"
  protocol_port    = 80
  loadbalancer_id  = openstack_lb_loadbalancer_v2.lb_1.id
  connection_limit = 1024
}

resource "openstack_lb_pool_v2" "pool_1" {
  protocol    = "HTTP"
  lb_method   = "ROUND_ROBIN"
  listener_id = openstack_lb_listener_v2.listener_1.id
}

resource "openstack_lb_members_v2" "members_1" {
  pool_id = openstack_lb_pool_v2.pool_1.id

  dynamic "member" {
    for_each = openstack_compute_instance_v2.terraform-instance
    content {
      address = member.value.network[0].fixed_ip_v4
      protocol_port = 80
    }
  }
}

resource "openstack_lb_monitor_v2" "monitor_1" {
  pool_id        = openstack_lb_pool_v2.pool_1.id
  type           = "HTTP"
  delay          = 5
  timeout        = 5
  max_retries    = 3
  http_method    = "GET"
  url_path       = "/"
  expected_codes = 200

  depends_on = [
    openstack_lb_loadbalancer_v2.lb_1,
    openstack_lb_listener_v2.listener_1,
    openstack_lb_pool_v2.pool_1,
    openstack_lb_members_v2.members_1
  ]
}

###########################################################################
# Floating IP for Load Balancer
###########################################################################
resource "openstack_networking_floatingip_v2" "fip_1" {
  pool    = "ext_net"
  port_id = openstack_lb_loadbalancer_v2.lb_1.vip_port_id
}

output "loadbalancer_vip_addr" {
  value = openstack_networking_floatingip_v2.fip_1.address
}

###########################################################################
# Floating IP for instance[0] for SSH
###########################################################################
resource "openstack_networking_floatingip_v2" "fip_instance1" {
  pool = "ext_net"
}

data "openstack_networking_port_v2" "instance0_port" {
  device_id  = openstack_compute_instance_v2.terraform-instance[0].id
  network_id = openstack_networking_network_v2.terraform-network-1.id
}
resource "openstack_networking_floatingip_associate_v2" "fip_assoc_instance1" {
  floating_ip = openstack_networking_floatingip_v2.fip_instance1.address
  port_id     = data.openstack_networking_port_v2.instance0_port.id
}


output "ssh_debug_instance_ip" {
  value = openstack_networking_floatingip_v2.fip_instance1.address
}