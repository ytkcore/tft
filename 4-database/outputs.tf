# RDS Outputs
output "rds_primary_endpoint" {
  description = "RDS primary instance endpoint"
  value       = aws_db_instance.primary.endpoint
}

output "rds_primary_address" {
  description = "RDS primary instance address"
  value       = aws_db_instance.primary.address
}

output "rds_replica_endpoint" {
  description = "RDS read replica endpoint"
  value       = var.enable_read_replica ? aws_db_instance.replica[0].endpoint : null
}

output "rds_replica_address" {
  description = "RDS read replica address"
  value       = var.enable_read_replica ? aws_db_instance.replica[0].address : null
}

output "rds_database_name" {
  description = "Database name"
  value       = aws_db_instance.primary.db_name
}

output "rds_master_username" {
  description = "Database master username"
  value       = aws_db_instance.primary.username
  sensitive   = true
}

output "rds_port" {
  description = "Database port"
  value       = aws_db_instance.primary.port
}

output "db_credentials_secret_arn" {
  description = "ARN of Secrets Manager secret containing DB credentials"
  value       = aws_secretsmanager_secret.db_credentials.arn
}

output "db_credentials_secret_name" {
  description = "Name of Secrets Manager secret containing DB credentials"
  value       = aws_secretsmanager_secret.db_credentials.name
}

output "kms_key_id" {
  description = "KMS key ID for DB encryption"
  value       = var.enable_encryption ? aws_kms_key.db[0].id : null
}

output "kms_key_arn" {
  description = "KMS key ARN for DB encryption"
  value       = var.enable_encryption ? aws_kms_key.db[0].arn : null
}
