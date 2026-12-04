variable "aws_region" {
  type        = string
  description = "AWS region where the EKS cluster will be created"
  default     = "ap-south-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS CLI profile used by Terraform"
  default     = "terraform-lab"
}

variable "name" {
  type        = string
  description = "Name given to the new EKS cluster"
  default     = "online-boutique-eks"
}

variable "kubernetes_version" {
  type        = string
  description = "Kubernetes version for the EKS cluster"
  default     = "1.33"
}

variable "namespace" {
  type        = string
  description = "Kubernetes namespace for Online Boutique"
  default     = "default"
}

variable "filepath_manifest" {
  type        = string
  description = "Path to Online Boutique Kubernetes resources written using Kustomize"
  default     = "../kustomize/"
}

variable "memorystore" {
  type        = bool
  description = "If true, use Amazon ElastiCache Redis instead of in-cluster Redis"
  default     = false
}

variable "instance_types" {
  type        = list(string)
  description = "EC2 instance types for EKS worker nodes"
  default     = ["t3.large"]
}

variable "desired_nodes" {
  type        = number
  description = "Desired number of EKS worker nodes"
  default     = 2
}

variable "min_nodes" {
  type        = number
  description = "Minimum number of EKS worker nodes"
  default     = 1
}

variable "max_nodes" {
  type        = number
  description = "Maximum number of EKS worker nodes"
  default     = 3
}
