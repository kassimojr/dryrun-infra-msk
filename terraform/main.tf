provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "dryrun"
      ManagedBy = "terraform"
      Repo      = "dryrun-infra-msk"
    }
  }
}

# Lê os outputs de rede do stack dryrun-infra-core (vpc_id, private_subnet_ids, vpc_cidr_block)
data "terraform_remote_state" "core" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "dryrun-infra-core/terraform.tfstate"
    region = var.region
  }
}

locals {
  vpc_id   = data.terraform_remote_state.core.outputs.vpc_id
  vpc_cidr = data.terraform_remote_state.core.outputs.vpc_cidr_block
  # 2 brokers = 1 por AZ; usamos as duas primeiras subnets privadas
  broker_subnet_ids = slice(data.terraform_remote_state.core.outputs.private_subnet_ids, 0, 2)
}

# Security group: tráfego Kafka permitido apenas de dentro da VPC
resource "aws_security_group" "msk" {
  name        = "dryrun-msk"
  description = "Trafego Kafka (TLS/IAM) apenas de dentro da VPC"
  vpc_id      = local.vpc_id

  # 9098 = SASL/IAM (TLS); 9094 = TLS; 2181/2182 = ZooKeeper (gerenciado pela AWS)
  ingress {
    description = "Kafka SASL/IAM (TLS)"
    from_port   = 9098
    to_port     = 9098
    protocol    = "tcp"
    cidr_blocks = [local.vpc_cidr]
  }

  ingress {
    description = "Kafka TLS"
    from_port   = 9094
    to_port     = 9094
    protocol    = "tcp"
    cidr_blocks = [local.vpc_cidr]
  }

  egress {
    description = "Saida liberada"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "dryrun-msk"
  }
}

# Configuration do cluster (RF: sem auto-criação de tópicos; retenção 72h)
resource "aws_msk_configuration" "this" {
  name           = "dryrun-msk-config"
  kafka_versions = [var.kafka_version]

  server_properties = <<-PROPERTIES
    auto.create.topics.enable=false
    log.retention.hours=72
    default.replication.factor=2
    min.insync.replicas=1
  PROPERTIES
}

resource "aws_msk_cluster" "this" {
  cluster_name           = "dryrun-msk"
  kafka_version          = var.kafka_version
  number_of_broker_nodes = 2

  broker_node_group_info {
    instance_type   = var.broker_instance_type
    client_subnets  = local.broker_subnet_ids
    security_groups = [aws_security_group.msk.id]

    storage_info {
      ebs_storage_info {
        volume_size = var.broker_ebs_volume_size
      }
    }
  }

  configuration_info {
    arn      = aws_msk_configuration.this.arn
    revision = aws_msk_configuration.this.latest_revision
  }

  client_authentication {
    sasl {
      iam = true
    }
    # unauthenticated = false por padrão
  }

  encryption_info {
    encryption_in_transit {
      client_broker = "TLS"
      in_cluster    = true
    }
  }

  tags = {
    Name = "dryrun-msk"
  }
}
