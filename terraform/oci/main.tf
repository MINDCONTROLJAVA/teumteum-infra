# -----------------------------------------------------------------------------
# OCI Primary Skeleton: VCN, IGW, Route Table, Security List, ARM64 VM
# Existing OCI resources can be imported via `terraform import` if already live.
# -----------------------------------------------------------------------------

resource "oci_core_vcn" "primary" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = [var.vcn_cidr]
  display_name   = "${var.project_name}-primary-vcn"
  dns_label      = "teumteumvcn"
}

resource "oci_core_internet_gateway" "primary" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.primary.id
  display_name   = "${var.project_name}-primary-igw"
  enabled        = true
}

resource "oci_core_route_table" "primary" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.primary.id
  display_name   = "${var.project_name}-primary-rt"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.primary.id
  }
}

resource "oci_core_security_list" "primary" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.primary.id
  display_name   = "${var.project_name}-primary-sl"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    description = "HTTP ingress (Cloudflare / ACME)"
    protocol    = "6"
    source      = "0.0.0.0/0"
    tcp_options {
      min = 80
      max = 80
    }
  }

  ingress_security_rules {
    description = "HTTPS ingress (Cloudflare)"
    protocol    = "6"
    source      = "0.0.0.0/0"
    tcp_options {
      min = 443
      max = 443
    }
  }

  ingress_security_rules {
    description = "Restricted SSH bootstrap only (disable or limit to Tailnet after setup)"
    protocol    = "6"
    source      = var.allowed_ssh_cidr
    tcp_options {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_subnet" "primary" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.primary.id
  cidr_block                 = var.public_subnet_cidr
  display_name               = "${var.project_name}-primary-subnet"
  dns_label                  = "primarysub"
  route_table_id             = oci_core_route_table.primary.id
  security_list_ids          = [oci_core_security_list.primary.id]
  prohibit_public_ip_on_vnic = false
}

resource "oci_core_instance" "primary_arm_vm" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain
  display_name        = "${var.project_name}-primary-k3s-arm64"
  shape               = var.instance_shape

  shape_config {
    ocpus         = var.instance_ocpus
    memory_in_gbs = var.instance_memory_in_gbs
  }

  source_details {
    source_type             = "image"
    source_id               = var.ubuntu_arm64_image_ocid
    boot_volume_size_in_gbs = var.boot_volume_size_in_gbs
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.primary.id
    assign_public_ip = true
    display_name     = "${var.project_name}-primary-vnic"
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
  }
}

output "oci_primary_instance_id" {
  description = "OCI Primary ARM64 VM OCID."
  value       = oci_core_instance.primary_arm_vm.id
}

output "oci_primary_public_ip" {
  description = "OCI Primary ARM64 VM public IP."
  value       = oci_core_instance.primary_arm_vm.public_ip
}

output "oci_primary_private_ip" {
  description = "OCI Primary ARM64 VM private IP."
  value       = oci_core_instance.primary_arm_vm.private_ip
}
