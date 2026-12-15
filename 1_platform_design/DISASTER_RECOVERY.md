# Disaster Recovery & Rollback Runbook

## 1. Recovery Objectives (RPO / RTO)

| Failure Scenario | Recovery Mechanism | RPO | RTO |
| :--- | :--- | :---: | :---: |
| **Bad Application Release** | Helm `--atomic` auto-rollback / ArgoCD revision rollback | `0` | `< 2 mins` |
| **Single AZ Outage (`eu-central-1a`)** | EKS multi-AZ nodes + RDS Multi-AZ Standby failover | `< 5 secs` | `< 1 min` |
| **Database Corruption / Accidental Drop** | RDS Point-In-Time Recovery (14-day backup retention) | `< 5 mins` | `< 15 mins` |
| **Full Region Outage (`eu-central-1`)** | Promote `eu-west-1` RDS Read Replica + Route 53 DNS failover | `< 1 min` | `< 15 mins` |

---

## 2. Regional Failover Procedure (`eu-central-1` -> `eu-west-1`)

### Step 1: Promote Cross-Region RDS Read Replica
```bash
aws rds promote-read-replica \
  --db-instance-identifier hrs-platform-prod-pg-dr-replica \
  --region eu-west-1

aws rds wait db-instance-available \
  --db-instance-identifier hrs-platform-prod-pg-dr-replica \
  --region eu-west-1
```

### Step 2: Update SSM Parameter & Route 53 Failover
```bash
DR_ENDPOINT=$(aws rds describe-db-instances \
  --db-instance-identifier hrs-platform-prod-pg-dr-replica \
  --region eu-west-1 \
  --query 'DBInstances[0].Endpoint.Address' --output text)

aws ssm put-parameter \
  --name "/hrs-platform/prod/rds/endpoint" \
  --value "$DR_ENDPOINT" \
  --type String --overwrite --region eu-west-1
```
- Update Route 53 weighted/failover record to point to the `eu-west-1` ALB.

---

## 3. Application Rollback Procedures

### Helm Atomic Rollback
```bash
# View revision history
helm history hrs-platform -n team-alpha-prod

# Roll back to previous healthy revision
helm rollback hrs-platform <REVISION> -n team-alpha-prod --wait --timeout 5m
```

### ArgoCD GitOps Rollback
```bash
argocd app history team-alpha-prod
argocd app rollback team-alpha-prod <HISTORY_ID>
```
