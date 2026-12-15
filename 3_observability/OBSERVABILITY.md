# HRS Platform Observability Strategy (OpenTelemetry, New Relic, Grafana Cloud & CloudWatch)

## 1. Unified Telemetry Architecture
Our observability stack avoids vendor lock-in while fulfilling both enterprise APM/SLI tracking (**New Relic**) and cloud-native logs/metrics/synthetic monitoring (**Grafana Cloud + Alloy + Loki** + **AWS CloudWatch**):

1. **Application Instrumentation (OpenTelemetry OTLP)**:
   - All services (`backend`, `ai-service`, `frontend`) emit traces, metrics, and logs via **OTLP gRPC (`:4317`)** to the in-cluster **OTel Collector**.
   - The `k8sattributes` processor automatically enriches every span and metric with `k8s.namespace.name` and `tenant.id` (from namespace label `hrs.io/tenant`).
   - Tail-based sampling retains **100% of errors and slow requests (>500ms)** and samples 20% of healthy traffic to control ingestion costs.
   - The Collector dual-exports to **New Relic OTLP** (`otlp.eu01.nr-data.net`) and **Grafana Cloud OTLP**.

2. **Node & VM Log/Metric Collection (Grafana Alloy + Loki)**:
   - **Grafana Alloy** runs as a `DaemonSet` on every EKS node (and as a systemd agent on any standalone EC2 VM), scraping `/var/log` pod logs and node UNIX metrics (`prometheus.exporter.unix`), relabeling each stream with `tenant` and `namespace`, and pushing to **Grafana Cloud Loki** and **Prometheus**.

3. **External Synthetic Monitoring (Grafana Synthetics)**:
   - Multi-region probes (Frankfurt, London, Dublin) check public ALB endpoints every 60s:
     - `https://<ALB_DOMAIN>/health` (Frontend)
     - `https://<ALB_DOMAIN>/api/health` (Backend API)
     - `https://<ALB_DOMAIN>/ai/health` (AI Service)

4. **Infrastructure Alerting & Anti-Flapping (CloudWatch + EventBridge -> Slack/Teams)**:
   - Alarms follow strict naming: `[EC2-backend-high-cpu]`, `[EC2-ai-high-cpu]`, `[RDS-primary-high-cpu]`.
   - **False-Alarm Suppression**: Configured with `period = 60s`, `evaluation_periods = 5`, `datapoints_to_alarm = 4`. A transient 2-minute CPU spike will **not** page on-call engineers.
   - **EventBridge**: Captures sustained `ALARM` state transitions and routes them to SNS + Slack/Microsoft Teams webhooks.

---

## 2. Key Performance Indicators (SLIs / SLOs)

| Domain | SLI | SLO Target | Alert Threshold |
| :--- | :--- | :--- | :--- |
| **API Availability** | % of non-5xx responses on `/api/*` & `/ai/*` | **99.9%** (30-day) | < 99.5% over 5m |
| **API Latency** | P95 response time (`/api/*`) | **< 250ms** | > 400ms for 5m |
| **AI Inference Latency** | P95 response time (`/ai/*`) | **< 1,500ms** | > 2,500ms for 5m |
| **CI/CD Pipeline** | PR scan + build + staging deploy time | **< 10 mins** | > 15 mins |
| **Compute Saturation** | Node CPU Utilization | **< 80% sustained** | > 80% for 4/5 mins |
| **RDS Health** | Freeable Memory & Replication Lag | **Lag < 1000ms** | Lag > 5000ms |

---

## 3. Tenant Isolation in Monitoring Data
- **New Relic**: NRQL queries and team-scoped Data Access Policies filter by `WHERE tenant.id = '<team>'`.
- **Grafana Loki & Prometheus**: Alloy injects `tenant` labels from Kubernetes namespace metadata; Grafana RBAC/Data Source permissions restrict each engineering team to their own `tenant` label.
