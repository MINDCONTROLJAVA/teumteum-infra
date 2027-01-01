variable "project_name" {
  description = "Project identifier used for resource naming and tags."
  type        = string
  default     = "teumteum"
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "aws-dr"
}

variable "aws_region" {
  description = "AWS region for Cold DR standby environment."
  type        = string
  default     = "ap-northeast-2"
}

variable "availability_zone" {
  description = "Single AZ used for Cold DR 2-tier subnets to minimize cross-AZ traffic costs."
  type        = string
  default     = "ap-northeast-2a"
}

variable "vpc_cidr" {
  description = "CIDR block for the Cold DR VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the Public Subnet (NAT + Nginx EC2)."
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the Private Subnet (k3s EC2)."
  type        = string
  default     = "10.0.2.0/24"
}

variable "allowed_web_cidrs" {
  description = "CIDR blocks allowed to reach HTTP/HTTPS (80/443) on the Public Nginx EC2. Restrict to Cloudflare IPv4 ranges in production."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "public_instance_type" {
  description = "ARM64 instance type for Public NAT + Nginx Reverse Proxy."
  type        = string
  default     = "t4g.micro"
}

variable "private_instance_type" {
  description = "ARM64 instance type for Private single-node k3s cluster."
  type        = string
  default     = "t4g.medium"
}

variable "public_root_volume_size" {
  description = "Root EBS volume size (GiB) for Public EC2."
  type        = number
  default     = 16
}

variable "private_root_volume_size" {
  description = "Root EBS volume size (GiB) for Private k3s EC2 (OS + container images + PostgreSQL/Kafka PVC)."
  type        = number
  default     = 40
}

variable "flow_logs_retention_days" {
  description = "CloudWatch Logs retention period (days) for VPC Flow Logs."
  type        = number
  default     = 7
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the OIDC IAM role (format: org-or-user/repo)."
  type        = string
}

variable "github_allowed_branch" {
  description = "Git branch allowed to assume the GitHub Actions OIDC role."
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "Set to false if an OIDC provider for token.actions.githubusercontent.com already exists in the AWS account."
  type        = bool
  default     = true
}

variable "monthly_budget_limit_usd" {
  description = "Monthly AWS Budgets threshold in USD for cost overrun protection."
  type        = string
  default     = "1.0"
}

variable "budget_alert_emails" {
  description = "List of email addresses notified when AWS Budgets thresholds are exceeded."
  type        = list(string)
}
