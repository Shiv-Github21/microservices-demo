# --------------------------------------------------
# CREATE REDIS SECURITY GROUP
# --------------------------------------------------

resource "aws_security_group" "redis" {
  count = var.memorystore ? 1 : 0

  name        = "${var.name}-redis-sg"
  description = "Allow Redis access from the EKS VPC"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Redis access from VPC"
    from_port   = 6379
    to_port     = 6379
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.name}-redis-sg"
  }
}


# --------------------------------------------------
# CREATE ELASTICACHE SUBNET GROUP
# --------------------------------------------------

resource "aws_elasticache_subnet_group" "redis" {
  count = var.memorystore ? 1 : 0

  name       = "${var.name}-redis-subnet-group"
  subnet_ids = aws_subnet.public[*].id

  tags = {
    Name = "${var.name}-redis-subnet-group"
  }
}


# --------------------------------------------------
# CREATE AMAZON ELASTICACHE REDIS
# --------------------------------------------------

resource "aws_elasticache_replication_group" "redis_cart" {
  count = var.memorystore ? 1 : 0

  replication_group_id = "online-boutique-redis"

  description = "Redis cache for Online Boutique"

  engine         = "redis"
  engine_version = "7.1"
  node_type      = "cache.t3.micro"

  num_cache_clusters         = 1
  automatic_failover_enabled = false

  port = 6379

  parameter_group_name = "default.redis7"

  subnet_group_name = aws_elasticache_subnet_group.redis[0].name

  security_group_ids = [
    aws_security_group.redis[0].id
  ]

  at_rest_encryption_enabled = true
  transit_encryption_enabled = false

  apply_immediately = true

  tags = {
    Name = "online-boutique-redis"
  }
}


# --------------------------------------------------
# UPDATE KUSTOMIZE REDIS CONNECTION STRING
# --------------------------------------------------

resource "null_resource" "kustomization_update" {
  count = var.memorystore ? 1 : 0

  triggers = {
    redis_endpoint = aws_elasticache_replication_group.redis_cart[0].primary_endpoint_address
    redis_port     = tostring(aws_elasticache_replication_group.redis_cart[0].port)
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]

    command = <<-EOT
      sed -i \
        "s/REDIS_CONNECTION_STRING/${aws_elasticache_replication_group.redis_cart[0].primary_endpoint_address}:${aws_elasticache_replication_group.redis_cart[0].port}/g" \
        ../kustomize/components/memorystore/kustomization.yaml
    EOT
  }

  depends_on = [
    aws_elasticache_replication_group.redis_cart
  ]
}
