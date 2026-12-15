output "vpc_id" {
  description = "Primary VPC ID"
  value       = aws_vpc.main.id
}

output "eks_cluster_name" {
  description = "EKS Cluster Name"
  value       = aws_eks_cluster.main.name
}

output "alb_dns_name" {
  description = "Public ALB DNS Name (only public ingress)"
  value       = aws_lb.public.dns_name
}

output "cloudfront_domain" {
  description = "CloudFront CDN domain for S3 media/images"
  value       = aws_cloudfront_distribution.media.domain_name
}

output "rds_primary_endpoint" {
  description = "RDS PostgreSQL Multi-AZ Primary Endpoint (eu-central-1)"
  value       = aws_db_instance.primary.endpoint
}

output "rds_dr_replica_endpoint" {
  description = "RDS Cross-Region Read Replica Endpoint (eu-west-1)"
  value       = aws_db_instance.read_replica.endpoint
}

output "gha_oidc_plan_role_arn" {
  description = "GitHub Actions OIDC Role ARN for Terraform Plan"
  value       = aws_iam_role.gha_tf_plan.arn
}

output "gha_oidc_apply_main_role_arn" {
  description = "GitHub Actions OIDC Role ARN for Terraform Apply (main branch only)"
  value       = aws_iam_role.gha_tf_apply_main.arn
}

output "gha_oidc_ecr_deploy_role_arn" {
  description = "GitHub Actions OIDC Role ARN for ECR Push & EKS Deploy"
  value       = aws_iam_role.gha_ecr_deploy.arn
}
