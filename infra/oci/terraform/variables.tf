variable "tenancy_ocid" {
  description = "OCI tenancy OCID."
  type        = string
}

variable "user_ocid" {
  description = "OCI user OCID used by the API key."
  type        = string
}

variable "fingerprint" {
  description = "Fingerprint of the OCI API signing key."
  type        = string
}

variable "private_key_path" {
  description = "Local path to the OCI API private key (PEM)."
  type        = string
}

variable "region" {
  description = "OCI home region (Always Free A1 capacity must exist here)."
  type        = string
  default     = "sa-saopaulo-1"
}

variable "compartment_ocid" {
  description = "Compartment where all resources are created."
  type        = string
}

variable "ssh_public_key" {
  description = "SSH public key injected into every node (contents, not path)."
  type        = string
}

variable "admin_cidr" {
  description = "Only CIDR allowed to reach SSH (22) and the K3s API (6443). Use your /32."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "admin_cidr must be a valid CIDR and must not be 0.0.0.0/0 (zero-trust baseline)."
  }
}

variable "vcn_cidr" {
  description = "VCN CIDR block."
  type        = string
  default     = "10.42.0.0/16"
}

variable "subnet_cidr" {
  description = "Node subnet CIDR block."
  type        = string
  default     = "10.42.1.0/24"
}

variable "nodes" {
  description = "K3s nodes. Defaults consume the full Always Free A1 quota: 4 OCPU / 24 GB."
  type = map(object({
    role          = string
    ocpus         = number
    memory_in_gbs = number
  }))
  default = {
    "crucible-server-0" = { role = "server", ocpus = 2, memory_in_gbs = 12 }
    "crucible-agent-0"  = { role = "agent", ocpus = 1, memory_in_gbs = 6 }
    "crucible-agent-1"  = { role = "agent", ocpus = 1, memory_in_gbs = 6 }
  }

  validation {
    condition     = sum([for n in values(var.nodes) : n.ocpus]) <= 4 && sum([for n in values(var.nodes) : n.memory_in_gbs]) <= 24
    error_message = "Total A1 allocation exceeds the Always Free quota (4 OCPU / 24 GB)."
  }
}

variable "boot_volume_size_in_gbs" {
  description = "Boot volume per node. 3 x 50 GB = 150 GB, under the 200 GB Always Free limit."
  type        = number
  default     = 50
}
