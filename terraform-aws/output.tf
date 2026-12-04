# --------------------------------------------------
# EKS CLUSTER REGION
# --------------------------------------------------

output "cluster_location" {
  description = "AWS region of the EKS cluster"
  value       = var.aws_region
}


# --------------------------------------------------
# EKS CLUSTER NAME
# --------------------------------------------------

output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = aws_eks_cluster.my_cluster.name
}


# --------------------------------------------------
# EKS CLUSTER ENDPOINT
# --------------------------------------------------

output "cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = aws_eks_cluster.my_cluster.endpoint
}


# --------------------------------------------------
# VPC ID
# --------------------------------------------------

output "vpc_id" {
  description = "VPC ID used by EKS"
  value       = aws_vpc.main.id
}


# --------------------------------------------------
# NODE GROUP NAME
# --------------------------------------------------

output "node_group_name" {
  description = "EKS managed node group name"
  value       = aws_eks_node_group.nodes.node_group_name
}


# --------------------------------------------------
# KUBECONFIG COMMAND
# --------------------------------------------------

output "update_kubeconfig_command" {
  description = "Command to configure kubectl"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${aws_eks_cluster.my_cluster.name} --profile ${var.aws_profile}"
}
