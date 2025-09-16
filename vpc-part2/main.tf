# main.tf
# Basic Terraform configuration with the NSX provider

terraform {
  required_providers {
    nsxt = {
      source  = "vmware/nsxt"
      version = ">= 3.4.0"
    }
  }
  required_version = ">= 0.13"
}
# Define variables in a separate variables.tf file or inline here
# variable "nsxt_host" {default = "nsx01.vcf.lab"}
# variable "nsxt_username" {default = "admin"}
# variable "nsxt_password" {default = "VMware1!VMware1!"}

provider "nsxt" {
  # Example: host = "nsx-manager.example.com"
  host                  = "nsx01.vcf.lab"
  username              = "admin"
  password              = "VMware1!VMware1!"
  allow_unverified_ssl  = true
}

resource "nsxt_policy_distributed_vlan_connection" "vlan14" {
  display_name = "VLAN 14 Connection"
  gateway_addresses = ["172.16.14.1/24"]
  vlan_id = 14
}

resource "nsxt_policy_ip_block" "AndyExtIPBlock" {
  display_name = "Andy IP Block"
  cidr         = "172.16.14.0/24"
  visibility = "EXTERNAL"
}
resource "nsxt_policy_project" "AndyProject" {
  display_name        = "Andy"
  short_id            = "andy"
  tgw_external_connections = [nsxt_policy_distributed_vlan_connection.vlan14.path]
  external_ipv4_blocks = [nsxt_policy_ip_block.AndyExtIPBlock.path]
}

data "nsxt_policy_transit_gateway" "AndyDTGW" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
  }
  display_name    = "Default Transit Gateway"
}

resource "nsxt_policy_transit_gateway_attachment" "AndyDTGWAttach" {
  display_name        = "Andy DTGW Attachment"
  parent_path         = data.nsxt_policy_transit_gateway.AndyDTGW.path
  connection_path = nsxt_policy_distributed_vlan_connection.vlan14.path
}

resource "nsxt_policy_ip_block" "AndyTGWIPBlock" {
  display_name = "Andy TGW Private IP Block"
  cidr         = "172.16.114.0/24"
  visibility = "PRIVATE"
  context {
    project_id = nsxt_policy_project.AndyProject.id
  }
}

resource "nsxt_vpc_connectivity_profile" "AndyConnProfile" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
  }
  display_name = "Andy Connectivity Profile"
  transit_gateway_path = data.nsxt_policy_transit_gateway.AndyDTGW.path
  private_tgw_ip_blocks = [nsxt_policy_ip_block.AndyTGWIPBlock.path]
  external_ip_blocks = [nsxt_policy_ip_block.AndyExtIPBlock.path]
}

resource "nsxt_vpc" "AndyVPC" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
  }
  display_name = "Andy VPC"
  private_ips = ["192.168.14.0/24"]
  short_id = "andyvpc"  
}

resource "nsxt_vpc_attachment" "AndyVPCAttachment" {
  display_name             = "Andy VPC Attachment"
  parent_path              = nsxt_vpc.AndyVPC.path
  vpc_connectivity_profile = nsxt_vpc_connectivity_profile.AndyConnProfile.path
}

resource "nsxt_vpc_subnet" "PublicSubnet" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
    vpc_id = nsxt_vpc.AndyVPC.id
  }
  display_name = "Public Subnet"
  ipv4_subnet_size = 16
  access_mode = "Public"
  depends_on = [ nsxt_vpc_attachment.AndyVPCAttachment ]
  dhcp_config {
    mode = "DHCP_SERVER"
  }
}

resource "nsxt_vpc_subnet" "PrivateTGWSubnet" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
    vpc_id = nsxt_vpc.AndyVPC.id
  }
  display_name = "Private TGW Subnet"
  ipv4_subnet_size = 16
  access_mode = "Private_TGW"
}

resource "nsxt_vpc_subnet" "PrivateSubnet" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
    vpc_id = nsxt_vpc.AndyVPC.id
  }
  display_name = "Private Subnet"
  ipv4_subnet_size = 16
  access_mode = "Private"
}

data "nsxt_policy_service" "icmp" {
  display_name = "ICMP ALL"
}

resource "nsxt_vpc_security_policy" "AndySecurityPolicy" {
  context {
    project_id = nsxt_policy_project.AndyProject.id
    vpc_id = nsxt_vpc.AndyVPC.id
  }
  display_name = "Andy Security Policy"
  description  = "Terraform provisioned Security Policy"


  rule {
    display_name       = "block_icmp"
    action             = "DROP"
    services           = [data.nsxt_policy_service.icmp.path]
  }

  lifecycle {
    create_before_destroy = true
  }
}



