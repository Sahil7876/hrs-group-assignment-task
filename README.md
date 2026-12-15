# HRS Group Platform Engineer Technical Assessment

A production-grade, multi-tenant cloud-native platform on **AWS (`eu-central-1` + `eu-west-1` DR)** built to support **20+ engineering teams (250+ engineers)** and scale to **50+ teams**.

![Platform Architecture Diagram](./1_platform_design/architecture-diagram.svg)

## Repository Structure

```text
.
├── .github/
│   ├── dependabot.yml                 # Automated dependency & security updates
│   └── workflows/
│       ├── infra-security-plan.yml    # PR gates: Checkov, Trivy, Semgrep, Terraform Plan (OIDC)
│       ├── infra-apply-main.yml       # Main-branch Terraform Apply (OIDC)
│       └── app-ci-cd.yml              # Unit tests -> Multi-stage Docker -> Trivy -> OIDC ECR -> Staging -> Prod
├── 1_platform_design/
│   ├── ARCHITECTURE.md                # Multi-tenancy, Scalability, eu-central-1 Costing, Trade-offs, DR
│   └── architecture-diagram.svg       # High-level platform architecture diagram
├── 2_infrastructure/
│   ├── terraform/                     # Modular AWS IaC (VPC, EKS, RDS Multi-Region, ALB+WAF, S3+CDN, OIDC, SSM/Secrets)
│   ├── helm/hrs-platform/             # Multi-service Helm chart (Staging & Prod parity)
│   └── argocd/                        # ArgoCD ApplicationSet for declarative multi-tenant GitOps
├── 3_observability/
│   ├── otel-collector/                # OpenTelemetry Collector (OTLP -> New Relic & Grafana Cloud)
│   ├── grafana-alloy-loki/            # Grafana Alloy DaemonSet (Loki logs & node metrics)
│   ├── cloudwatch-eventbridge/        # CloudWatch Alarms ([EC2-backend-high-cpu]) + EventBridge -> Slack/Teams
│   ├── synthetic-checks/              # Grafana Synthetic Monitoring (/api, /ai, /)
│   ├── new-relic/                     # New Relic One SLI/SLO dashboard JSON
│   └── OBSERVABILITY.md               # Monitoring strategy, KPIs, and tenant isolation
└── apps/
    ├── backend/                       # Node.js Express API (/api) + multi-stage Dockerfile + tests
    ├── ai-service/                    # Python FastAPI AI service (/ai) + multi-stage Dockerfile + tests
    └── frontend/                      # Web frontend (/) + Dockerfile + tests
```

---

## Setup & Deployment Instructions

### 1. GitHub Branch Protection & OIDC Setup (Zero Static Keys)
1. **Branch Protection on `main`**:
   - Enable **Require a pull request before merging** (no direct pushes to `main`; all changes flow `feature -> dev -> PR -> main`).
   - Require status checks: `Static Security Scans (Checkov, Trivy, Semgrep)`, `Terraform Format, Validate & Plan (OIDC)`, and `Unit Tests & SAST (Semgrep)`.
2. **Bootstrap AWS OIDC & Terraform**:
   ```bash
   cd 2_infrastructure/terraform
   terraform init
   terraform apply
   ```
3. **Configure GitHub Repository Variables** (Settings -> Secrets and variables -> Actions -> Variables):
   - `AWS_OIDC_PLAN_ROLE_ARN` -> output `gha_oidc_plan_role_arn`
   - `AWS_OIDC_APPLY_ROLE_ARN` -> output `gha_oidc_apply_main_role_arn` (restricted to `refs/heads/main`)
   - `AWS_OIDC_ECR_ROLE_ARN` -> output `gha_oidc_ecr_deploy_role_arn`
   - `AWS_OIDC_DEPLOY_ROLE_ARN` -> output `gha_oidc_ecr_deploy_role_arn`

### 2. Secrets Management
- RDS master credentials are generated and rotated automatically in **AWS Secrets Manager** (`manage_master_user_password = true`).
- Application API keys (New Relic License Key, Grafana Cloud API Key, Slack/Teams Webhook) are stored in **AWS Secrets Manager** (`hrs-platform/<env>/app-secrets`), never in Git or GitHub Actions plain secrets.
- Non-sensitive endpoints (RDS endpoint, CloudFront domain) are published to **AWS SSM Parameter Store**.

### 3. Rollback Strategy
- **Helm Atomic Rollback**: Deployments use `helm upgrade --install --atomic --timeout 5m`, automatically reverting on failure. Manual rollback: `helm rollback hrs-platform <revision> -n <namespace>`.
- **ArgoCD Rollback**: `argocd app rollback hrs-platform-prod <history-id>`.
- **Database PITR**: RDS PostgreSQL retains **14 days** of automated backups plus a Cross-Region Read Replica in `eu-west-1`.
