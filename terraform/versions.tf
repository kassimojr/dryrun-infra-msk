terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    # Bucket e tabela de lock criados pelo bootstrap documentado no dryrun-infra-core.
    # O bucket contém o account_id, então é informado via -backend-config no init:
    #   terraform init -backend-config="bucket=dryrun-terraform-state-<account_id>"
    key            = "dryrun-infra-msk/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "dryrun-terraform-lock"
    encrypt        = true
  }
}
