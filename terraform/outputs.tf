output "cluster_arn" {
  description = "ARN do cluster MSK"
  value       = aws_msk_cluster.this.arn
}

output "bootstrap_brokers_sasl_iam" {
  description = "Endpoints bootstrap SASL/IAM (porta 9098)"
  value       = aws_msk_cluster.this.bootstrap_brokers_sasl_iam
}

output "cluster_security_group_id" {
  description = "Security group do cluster MSK"
  value       = aws_security_group.msk.id
}
