# --------------------------------------------------
# LOCAL VARIABLES
# --------------------------------------------------

locals {
  cluster_name = var.name

  availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    2
  )

  common_tags = {
    Project     = "Online-Boutique"
    Environment = "Dev"
    ManagedBy   = "Terraform"
  }
}


# --------------------------------------------------
# GET AVAILABLE AVAILABILITY ZONES
# --------------------------------------------------

data "aws_availability_zones" "available" {
  state = "available"
}


# --------------------------------------------------
# GET CURRENT AWS ACCOUNT IDENTITY
# --------------------------------------------------

data "aws_caller_identity" "current" {}


# --------------------------------------------------
# CREATE VPC
# --------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "${var.name}-vpc"
  })
}


# --------------------------------------------------
# CREATE INTERNET GATEWAY
# --------------------------------------------------

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.name}-igw"
  })
}


# --------------------------------------------------
# CREATE PUBLIC SUBNETS
# --------------------------------------------------

resource "aws_subnet" "public" {
  count = 2

  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.${count.index + 1}.0/24"
  availability_zone       = local.availability_zones[count.index]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name                                = "${var.name}-public-${count.index + 1}"
    "kubernetes.io/cluster/${var.name}" = "shared"
    "kubernetes.io/role/elb"            = "1"
  })
}


# --------------------------------------------------
# CREATE ROUTE TABLE
# --------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(local.common_tags, {
    Name = "${var.name}-public-route-table"
  })
}


# --------------------------------------------------
# ASSOCIATE SUBNETS WITH ROUTE TABLE
# --------------------------------------------------

resource "aws_route_table_association" "public" {
  count = 2

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}


# --------------------------------------------------
# EKS CLUSTER IAM ROLE
# --------------------------------------------------

resource "aws_iam_role" "eks_cluster_role" {
  name = "${var.name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "eks.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = local.common_tags
}


# --------------------------------------------------
# ATTACH EKS CLUSTER POLICY
# --------------------------------------------------

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  role = aws_iam_role.eks_cluster_role.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}


# --------------------------------------------------
# EKS WORKER NODE IAM ROLE
# --------------------------------------------------

resource "aws_iam_role" "eks_node_role" {
  name = "${var.name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "ec2.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = local.common_tags
}


# --------------------------------------------------
# ATTACH WORKER NODE POLICIES
# --------------------------------------------------

resource "aws_iam_role_policy_attachment" "worker_node_policy" {
  role = aws_iam_role.eks_node_role.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "cni_policy" {
  role = aws_iam_role.eks_node_role.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "ecr_policy" {
  role = aws_iam_role.eks_node_role.name

  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
}


# --------------------------------------------------
# CREATE EKS CLUSTER
# --------------------------------------------------

resource "aws_eks_cluster" "my_cluster" {
  name     = var.name
  role_arn = aws_iam_role.eks_cluster_role.arn
  version  = var.kubernetes_version

  access_config {
    authentication_mode = "API_AND_CONFIG_MAP"
  }

  vpc_config {
    subnet_ids = aws_subnet.public[*].id

    endpoint_private_access = true
    endpoint_public_access  = true
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy,
    aws_route_table_association.public
  ]

  tags = local.common_tags
}


# --------------------------------------------------
# CREATE EKS MANAGED NODE GROUP
# --------------------------------------------------

resource "aws_eks_node_group" "nodes" {
  cluster_name    = aws_eks_cluster.my_cluster.name
  node_group_name = "${var.name}-node-group"
  node_role_arn   = aws_iam_role.eks_node_role.arn

  subnet_ids = aws_subnet.public[*].id

  instance_types = var.instance_types
  capacity_type  = "ON_DEMAND"

  scaling_config {
    desired_size = var.desired_nodes
    min_size     = var.min_nodes
    max_size     = var.max_nodes
  }

  update_config {
    max_unavailable = 1
  }

  depends_on = [
    aws_iam_role_policy_attachment.worker_node_policy,
    aws_iam_role_policy_attachment.cni_policy,
    aws_iam_role_policy_attachment.ecr_policy
  ]

  tags = local.common_tags
}


# --------------------------------------------------
# GIVE TERRAFORM'S IAM USER ACCESS TO EKS
# --------------------------------------------------

resource "aws_eks_access_entry" "terraform_user" {
  cluster_name  = aws_eks_cluster.my_cluster.name
  principal_arn = data.aws_caller_identity.current.arn
  type          = "STANDARD"
}


# --------------------------------------------------
# ASSIGN EKS CLUSTER ADMIN PERMISSION
# --------------------------------------------------

resource "aws_eks_access_policy_association" "terraform_admin" {
  cluster_name  = aws_eks_cluster.my_cluster.name
  principal_arn = aws_eks_access_entry.terraform_user.principal_arn

  policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}


# --------------------------------------------------
# GET EKS CLUSTER CREDENTIALS AND DEPLOY APPLICATION
# --------------------------------------------------

resource "null_resource" "apply_deployment" {

  triggers = {
    cluster_name = aws_eks_cluster.my_cluster.name
    manifest     = var.filepath_manifest
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]

    command = <<-EOT
      AWS_PROFILE=${var.aws_profile} aws eks update-kubeconfig \
        --region ${var.aws_region} \
        --name ${aws_eks_cluster.my_cluster.name}

      kubectl apply -k ${var.filepath_manifest} -n ${var.namespace}
    EOT
  }

  depends_on = [
    aws_eks_node_group.nodes,
    aws_eks_access_policy_association.terraform_admin,
    null_resource.kustomization_update
  ]
}


# --------------------------------------------------
# WAIT FOR ALL PODS TO BECOME READY
# --------------------------------------------------

resource "null_resource" "wait_conditions" {

  triggers = {
    deployment_id = null_resource.apply_deployment.id
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]

    command = <<-EOT
      kubectl wait \
        --for=condition=Ready \
        pods \
        --all \
        -n ${var.namespace} \
        --timeout=600s
    EOT
  }

  depends_on = [
    null_resource.apply_deployment
  ]
}
