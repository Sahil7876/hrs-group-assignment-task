# ------------------------------------------------------------------------------
# SSM Parameter Store (Non-Sensitive Platform Config) & Secrets Manager
# ------------------------------------------------------------------------------
resource "aws_ssm_parameter" "rds_endpoint" {
  name        = "/${var.project_name}/${var.environment}/rds/endpoint"
  description = "Primary RDS PostgreSQL endpoint"
  type        = "SecureString"
  key_id      = aws_kms_key.platform.arn
  value       = aws_db_instance.primary.endpoint
}

resource "aws_ssm_parameter" "rds_replica_endpoint" {
  name        = "/${var.project_name}/${var.environment}/rds/read_replica_endpoint"
  description = "Cross-region RDS read replica endpoint in ${var.dr_region}"
  type        = "SecureString"
  key_id      = aws_kms_key.platform.arn
  value       = aws_db_instance.read_replica.endpoint
}

resource "aws_ssm_parameter" "cdn_domain" {
  name        = "/${var.project_name}/${var.environment}/cdn/domain"
  description = "CloudFront CDN domain for media/images"
  type        = "SecureString"
  key_id      = aws_kms_key.platform.arn
  value       = aws_cloudfront_distribution.media.domain_name
}

resource "aws_secretsmanager_secret" "app_secrets" {
  name                    = "${var.project_name}/${var.environment}/app-secrets"
  description             = "Application runtime secrets (API keys, webhooks) - populated out-of-band"
  kms_key_id              = aws_kms_key.platform.arn
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "app_secrets_init" {
  secret_id = aws_secretsmanager_secret.app_secrets.id
  secret_string = jsonencode({
    OTEL_EXPORTER_OTLP_HEADERS = "api-key=REPLACE_VIA_CONSOLE_OR_CLI"
    NEW_RELIC_LICENSE_KEY      = "REPLACE_VIA_CONSOLE_OR_CLI"
    GRAFANA_CLOUD_API_KEY      = "REPLACE_VIA_CONSOLE_OR_CLI"
    ALERT_WEBHOOK_URL          = var.slack_webhook_url
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}
