# HRS Group Multi-Tenant Platform Architecture

## 1. Executive Summary
This document defines a production-grade, multi-tenant cloud-native platform on **AWS (`eu-central-1` primary, `eu-west-1` DR)** designed to support **20+ engineering teams (250+ engineers)** today and scale seamlessly to **50+ teams (600+ engineers)**.

The architecture emphasizes:
- **Zero Static Credentials**: GitHub Actions authenticates to AWS via **OIDC**; workloads use **IAM Roles for Service Accounts (IRSA)**; secrets reside in **AWS Secrets Manager** and **SSM Parameter Store**.
- **Strict Network & Tenant Isolation**: Only the **Application Load Balancer (ALB)** (protected by **AWS WAFv2**) and **CloudFront CDN** are internet-facing. All compute, AI, and database tiers run in private subnets.
- **GitOps & Automated Security Gates**: Branch protection enforces PRs from `dev` to `main`, gated by **Checkov**, **Trivy**, **Semgrep**, **Dependabot**, unit tests, and production-parity **Staging** validation before **Production** rollout via **ArgoCD & Helm**.
- **Unified Observability**: **OpenTelemetry** exports tenant-attributed traces/metrics to **New Relic** and **Grafana Cloud (Alloy + Loki)**, complemented by **CloudWatch Alarms** (`[EC2-backend-high-cpu]`) routed through **EventBridge** to **Slack/Teams** with anti-flapping thresholds.

![Platform Architecture Diagram](./architecture-diagram.svg)

---

## 2. Multi-Tenancy Isolation Strategy & Security Model

We adopt **Soft-to-Hard Hybrid Multi-Tenancy** on shared Amazon EKS clusters (one cluster per environment: `staging` and `prod`, with optional dedicated node pools for noisy or regulated tenants).

| Isolation Layer | Mechanism | Enforcement |
| :--- | :--- | :--- |
| **Compute & Blast Radius** | Dedicated Kubernetes Namespace per team (`team-<name>-staging`, `team-<name>-prod`) | Provisioned declaratively via Terraform / ArgoCD `ApplicationSet` |
| **Resource Fairness** | `ResourceQuota` & `LimitRange` per namespace | Prevents noisy-neighbor CPU/memory exhaustion |
| **Network Segmentation** | Kubernetes `NetworkPolicy` (default-deny ingress/egress) + AWS Security Groups | Allows only ALB -> Ingress, service-to-service, DNS, and RDS/Secrets egress |
| **Identity & Access** | Kubernetes `RBAC` scoped to team namespace + AWS `IRSA` | Teams can only deploy/view their own namespace; pods assume least-privilege IAM roles |
| **Data & Secrets** | Logical DB/schema per tenant in RDS + KMS-encrypted Secrets Manager paths (`/hrs/<env>/<team>/*`) | Zero cross-tenant secret or DB access |
| **Observability** | Mandatory `tenant.id` / `service.namespace` OTel resource attributes | Tenant-filtered dashboards & alerting in New Relic and Grafana |
| **Supply Chain & IaC** | Checkov, Trivy (IaC + Container), Semgrep, Dependabot | Blocks CRITICAL/HIGH CVEs and misconfigurations before merge |
| **Edge Security** | AWS WAFv2 (OWASP Core, Known Bad Inputs, Rate Limiting) on ALB + S3 OAC on CloudFront | Blocks L7 attacks; S3 buckets are 100% private |

---

## 3. Scalability Approach (20 -> 50+ Teams)

1. **Compute Autoscaling (Karpenter + Right-Sized Instance Types)**:
   - **Backend API (`/api`)**: CPU-intensive workloads run on **Compute-Optimized `c6i.large` / `c6i.xlarge`** instances.
   - **AI Inference (`/ai`)**: Heavy compute/ML workloads run on **`c6i.2xlarge`** (or **`g5.xlarge`** GPU nodes when needed).
   - **Frontend & Platform**: General-purpose **`m6i.large`** / **`t3.medium`** instances.
   - **Karpenter** provisions right-sized nodes in under 60 seconds and consolidates underutilized nodes automatically, supporting 50+ teams without manual node-group management.
2. **Declarative Team Onboarding (ArgoCD `ApplicationSet`)**:
   - Adding team #21 through #50 requires only adding an entry to the GitOps team list (`2_infrastructure/argocd/applicationset-tenants.yaml`). ArgoCD automatically creates the namespace, quotas, NetworkPolicies, and Helm releases.
3. **Database Scaling**:
   - **RDS PostgreSQL Multi-AZ** (`eu-central-1`) handles transactional writes with automatic failover.
   - **Cross-Region Read Replica** (`eu-west-1`) offloads read-heavy analytics/reporting and provides regional DR.
   - **RDS Proxy** (optional at 40+ teams) pools connections across hundreds of microservices.
4. **CI/CD Runner Scaling**:
   - GitHub-hosted runners for standard builds, with **Actions Runner Controller (ARC)** on EKS for private VPC-bound or high-concurrency team builds.

---

## 4. Cost Estimation for AWS `eu-central-1` (Monthly Estimate)

> Estimates use AWS `eu-central-1` (Frankfurt) On-Demand + 1-Year Savings Plan / Spot mix pricing.

| Component | 20 Teams (250+ Eng) | 50 Teams (600+ Eng) | Notes |
| :--- | :---: | :---: | :--- |
| **EKS Control Plane** (Staging + Prod) | \$146 | \$146 | \$73/cluster/month |
| **EKS Compute (Karpenter: `c6i`, `m6i`, Spot)** | \$1,650 | \$3,800 | ~15–20 nodes (20 teams) -> ~40–50 nodes (50 teams) |
| **RDS PostgreSQL Multi-AZ + `eu-west-1` Replica** | \$680 | \$1,350 | `db.r6g.large` -> `db.r6g.xlarge` + gp3 storage (14d backups) |
| **ALB + AWS WAFv2 + NAT Gateways (3 AZs)** | \$310 | \$390 | 3 NAT GWs (~\$100/mo) + VPC S3 Endpoint eliminates NAT fees for S3/ECR |
| **S3 + CloudFront CDN + ECR** | \$90 | \$210 | Lifecycle rules + Intelligent-Tiering |
| **Observability (CloudWatch + OTel/New Relic/Grafana)** | \$350 | \$750 | Metric/log filtering & sampling at OTel Collector |
| **Estimated Monthly Total** | **~\$3,226 / mo** | **~\$6,646 / mo** | **~\$12.90/eng (20 teams) -> ~\$11.08/eng (50 teams)** |

### Cost Optimization Strategies
- **Karpenter Consolidation & Spot**: Run Staging and stateless batch/worker pods on EC2 Spot (up to 70% savings).
- **VPC Gateway Endpoints (S3 & DynamoDB) + Interface Endpoints (ECR/STS)**: Avoids NAT Gateway per-GB data processing fees for container image pulls.
- **S3 Lifecycle Policies**: Transition old artifacts/logs to S3 Standard-IA after 30 days and expire non-current versions after 90 days.
- **Telemetry Sampling**: Tail-based sampling in the OTel Collector keeps 100% of error/slow traces while sampling healthy 2xx traces at 10–20%.

---

## 5. Key Design Trade-Offs & Rationale

| Decision | Alternative Considered | Rationale |
| :--- | :--- | :--- |
| **Shared EKS Cluster per Env + Namespace Isolation** | Cluster-per-Team (20–50 EKS clusters) | Saves \$3,650+/mo in control plane fees and reduces operational toil; NetworkPolicies + RBAC + Quotas provide strong isolation. |
| **OIDC Role Federation** | IAM Users & Static Access Keys | Eliminates long-lived credential leakage; tokens expire in minutes and are bound to specific GitHub repo/branch (`main`). |
| **ArgoCD + Helm (GitOps)** | Push-based `kubectl apply` from CI | Provides drift detection, declarative audit trail, and 1-click/automated rollbacks. |
| **RDS Multi-AZ + Cross-Region Read Replica** | Single-AZ RDS | Guarantees <60s AZ failover, 14-day PITR, and regional DR capability in `eu-west-1`. |
| **OTel Collector Dual-Export (New Relic + Grafana)** | Vendor-locked proprietary agents | Avoids lock-in; single instrumentation pipeline feeds both New Relic (APM/SLIs) and Grafana Cloud (Alloy/Loki). |

---

## 6. Disaster Recovery & Rollback Strategy

- **Application Rollback**:
  - Helm deployments use `--atomic --timeout 5m`, automatically reverting failed releases.
  - ArgoCD maintains revision history (`argocd app rollback <app> <revision>`), and ECR uses **immutable Semantic Versioning tags** (`v1.2.3`).
- **Database Recovery**:
  - **14-day automated backup retention** with Point-In-Time Recovery (PITR) to any second within the retention window.
  - **RPO < 5 seconds / RTO < 1 minute** for AZ failure (Multi-AZ Standby).
  - **RPO < 1 minute / RTO < 15 minutes** for Regional failure (promote `eu-west-1` Cross-Region Read Replica).
- **Infrastructure Recovery**:
  - 100% declarative Terraform + Helm + ArgoCD state stored in Git and versioned S3 backend.
