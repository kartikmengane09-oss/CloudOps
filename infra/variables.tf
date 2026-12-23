variable "project_name" {
  description = "Prefix used for naming AWS resources."
  type        = string
  default     = "deploypilot"
}

variable "environment" {
  description = "Deployment environment label."
  type        = string
  default     = "production"
}

variable "aws_region" {
  description = "AWS region to deploy into (matches s3Service.js / cloudwatchService.js)."
  type        = string
  default     = "eu-north-1"
}

variable "availability_zone" {
  description = "Availability Zone for the single-AZ hobby VPC layout."
  type        = string
  default     = "eu-north-1a"
}

variable "vpc_cidr" {
  description = "CIDR block for the DeployPilot VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (hosts Nginx reverse proxy / bastion)."
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet (hosts isolated Node.js app server)."
  type        = string
  default     = "10.0.2.0/24"
}

variable "public_instance_type" {
  description = "EC2 instance type for the public Nginx reverse proxy."
  type        = string
  default     = "t3.micro"
}

variable "private_instance_type" {
  description = "EC2 instance type for the private DeployPilot app server."
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Name of an existing EC2 key pair for SSH access."
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "CIDR allowed to SSH into the public Nginx/bastion host. Restrict to your IP (e.g. x.x.x.x/32)."
  type        = string
}

variable "s3_bucket_name" {
  description = "S3 bucket name for deployment history backups."
  type        = string
  default     = "cloudops-deploypilot-bucket"
}

variable "app_port" {
  description = "Port the Node.js Express application listens on inside the private subnet."
  type        = number
  default     = 3000
}

# ── Optional DNS (not required for hobby projects) ────────────────────────────
variable "domain_name" {
  description = "Optional custom domain (leave empty if using the generated *.sslip.io hostname or plain Elastic IP)."
  type        = string
  default     = ""
}

variable "create_dns_record" {
  description = "Set true only when managing a Route 53 hosted zone for domain_name."
  type        = bool
  default     = false
}

variable "route53_zone_id" {
  description = "Existing Route 53 Hosted Zone ID (required only when create_dns_record = true)."
  type        = string
  default     = ""
}
