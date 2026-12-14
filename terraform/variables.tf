variable "region" {
  type    = string
  default = "ap-southeast-1"
}

variable "name" {
  description = "Your name, used in ECR repository naming"
  type        = string
  default     = "izzuddin"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/24"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.0.0/25"
}

variable "private_subnet_cidr" {
  type    = string
  default = "10.0.0.128/25"
}

variable "web_private_ip" {
  type    = string
  default = "10.0.0.5"
}

variable "controller_private_ip" {
  type    = string
  default = "10.0.0.135"
}

variable "monitoring_private_ip" {
  type    = string
  default = "10.0.0.136"
}

variable "instance_type" {
  description = "Instance type for web server and controller"
  type        = string
  default     = "t3.micro"
}

variable "monitoring_instance_type" {
  description = "Prometheus + Grafana + cloudflared need a little more memory"
  type        = string
  default     = "t3.small"
}

variable "repo_url" {
  description = "Public repo the controller clones its Ansible code from"
  type        = string
  default     = "https://github.com/izueibrahim/devops-bootcamp-project.git"
}
