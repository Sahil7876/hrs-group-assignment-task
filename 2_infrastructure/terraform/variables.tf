variable "project_name" {
  description = "Platform project identifier"
  type        = string
  default     = "hrs-platform"
}

variable "environment" {
  description = "Deployment environment (staging or prod)"
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["staging", "prod"], var.environment)
    error_message = "Environment must be either 'staging' or 'prod'."
  }
}

variable "aws_region" {
  description = "Primary AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "dr_region" {
  description = "Disaster recovery AWS region for RDS cross-region read replica"
  type        = string
  default     = "eu-west-1"
}

variable "github_repo" {
  description = "GitHub repository in owner/name format for OIDC trust policy"
  type        = string
  default     = "Sahil7876/hrs-group-assignment-task"
}

variable "vpc_cidr" {
  description = "CIDR block for primary VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones in primary region"
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]
}

variable "eks_version" {
  description = "Amazon EKS Kubernetes version"
  type        = string
  default     = "1.32"
}

variable "acm_certificate_arn" {
  description = "ACM Certificate ARN for ALB HTTPS listener (TLS 1.3)"
  type        = string
  default     = ""
}

variable "dr_vpc_cidr" {
  description = "CIDR block for DR VPC in eu-west-1"
  type        = string
  default     = "10.30.0.0/16"
}

variable "tenant_teams" {
  description = "List of engineering teams onboarded as isolated Kubernetes namespaces"
  type        = list(string)
  default = [
    "team-alpha",
    "team-beta",
    "team-gamma",
    "team-delta",
    "team-ai",
    "team-payments"
  ]
}

variable "rds_instance_class" {
  description = "RDS PostgreSQL instance class"
  type        = string
  default     = "db.r6g.large"
}

variable "slack_webhook_url" {
  description = "Optional Slack/Teams webhook URL stored in Secrets Manager (leave empty to configure manually)"
  type        = string
  default     = ""
  sensitive   = true
}
