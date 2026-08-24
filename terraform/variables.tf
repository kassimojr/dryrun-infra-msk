variable "region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

variable "state_bucket" {
  description = "Bucket S3 do estado remoto do Terraform (dryrun-terraform-state-<account_id>)"
  type        = string
}

variable "kafka_version" {
  description = "Versão do Kafka do cluster MSK"
  type        = string
  default     = "3.6.0"
}

variable "broker_instance_type" {
  description = "Tipo de instância dos brokers (kafka.t3.small para demo; produção usaria kafka.m5.large+)"
  type        = string
  default     = "kafka.t3.small"
}

variable "broker_ebs_volume_size" {
  description = "Tamanho (GB) do volume EBS por broker"
  type        = number
  default     = 100
}
