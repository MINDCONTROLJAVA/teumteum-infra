variable "project_name" {
  description = "Project identifier used for OCI resource naming."
  type        = string
  default     = "teumteum"
}

variable "oci_region" {
  description = "OCI region identifier (e.g., ap-chuncheon-1 or ap-seoul-1)."
  type        = string
  default     = "ap-chuncheon-1"
}

variable "compartment_ocid" {
  description = "OCI Compartment OCID where Primary resources live."
  type        = string
}

variable "availability_domain" {
  description = "OCI Availability Domain name (e.g., ABCD:AP-CHUNCHEON-1-AD-1)."
  type        = string
}

variable "vcn_cidr" {
  description = "CIDR block for the OCI Primary VCN."
  type        = string
  default     = "10.10.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the OCI Primary Subnet."
  type        = string
  default     = "10.10.1.0/24"
}

variable "instance_shape" {
  description = "OCI Always Free ARM64 compute shape."
  type        = string
  default     = "VM.Standard.A1.Flex"
}

variable "instance_ocpus" {
  description = "Number of Ampere ARM64 OCPUs."
  type        = number
  default     = 4
}

variable "instance_memory_in_gbs" {
  description = "Memory in GBs for the OCI ARM64 VM."
  type        = number
  default     = 24
}

variable "boot_volume_size_in_gbs" {
  description = "Boot volume size in GBs for the OCI ARM64 VM."
  type        = number
  default     = 100
}

variable "ubuntu_arm64_image_ocid" {
  description = "OCI Ubuntu 24.04 ARM64 platform image OCID for the target region."
  type        = string
}

variable "ssh_public_key" {
  description = "SSH public key for initial OCI VM bootstrap (prefer Tailscale SSH after bootstrap)."
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "Restricted CIDR allowed for initial SSH bootstrap (e.g., Tailscale/admin IP /32)."
  type        = string
}
