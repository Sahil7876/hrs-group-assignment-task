# ------------------------------------------------------------------------------
# Multi-Tenant Kubernetes Isolation: Namespaces, Quotas, NetworkPolicies & RBAC
# Supports 20 -> 50+ Engineering Teams declaratively
# ------------------------------------------------------------------------------
resource "kubernetes_namespace" "tenants" {
  for_each = toset(var.tenant_teams)

  metadata {
    name = "${each.key}-${var.environment}"
    labels = {
      "hrs.io/tenant"                      = each.key
      "hrs.io/environment"                 = var.environment
      "pod-security.kubernetes.io/enforce" = "restricted"
    }
  }
}

resource "kubernetes_resource_quota" "tenants" {
  for_each = toset(var.tenant_teams)

  metadata {
    name      = "${each.key}-quota"
    namespace = kubernetes_namespace.tenants[each.key].metadata[0].name
  }

  spec {
    hard = {
      "requests.cpu"    = var.environment == "prod" ? "16" : "8"
      "requests.memory" = var.environment == "prod" ? "32Gi" : "16Gi"
      "limits.cpu"      = var.environment == "prod" ? "32" : "16"
      "limits.memory"   = var.environment == "prod" ? "64Gi" : "32Gi"
      "pods"            = "50"
    }
  }
}

resource "kubernetes_limit_range" "tenants" {
  for_each = toset(var.tenant_teams)

  metadata {
    name      = "${each.key}-limits"
    namespace = kubernetes_namespace.tenants[each.key].metadata[0].name
  }

  spec {
    limit {
      type = "Container"
      default = {
        cpu    = "500m"
        memory = "512Mi"
      }
      default_request = {
        cpu    = "100m"
        memory = "128Mi"
      }
    }
  }
}

# Default-Deny Cross-Tenant Ingress, allow same-namespace + Ingress/ALB + Monitoring
resource "kubernetes_network_policy" "tenant_isolation" {
  for_each = toset(var.tenant_teams)

  metadata {
    name      = "tenant-isolation-policy"
    namespace = kubernetes_namespace.tenants[each.key].metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress", "Egress"]

    ingress {
      from {
        pod_selector {}
      }
      from {
        namespace_selector {
          match_labels = {
            "kubernetes.io/metadata.name" = "kube-system"
          }
        }
      }
      from {
        namespace_selector {
          match_labels = {
            "kubernetes.io/metadata.name" = "observability"
          }
        }
      }
    }

    egress {
      to {
        pod_selector {}
      }
    }

    # Allow DNS (UDP+TCP 53), OTel Collector (4317/4318), RDS (5432), and HTTPS (443)
    egress {
      ports {
        port     = 53
        protocol = "UDP"
      }
      ports {
        port     = 53
        protocol = "TCP"
      }
      ports {
        port     = 4317
        protocol = "TCP"
      }
      ports {
        port     = 4318
        protocol = "TCP"
      }
      ports {
        port     = 5432
        protocol = "TCP"
      }
      ports {
        port     = 443
        protocol = "TCP"
      }
    }
  }
}

# Namespace-Scoped RBAC Role per Team
resource "kubernetes_role" "team_developer" {
  for_each = toset(var.tenant_teams)

  metadata {
    name      = "${each.key}-developer"
    namespace = kubernetes_namespace.tenants[each.key].metadata[0].name
  }

  rule {
    api_groups = ["", "apps", "autoscaling", "networking.k8s.io"]
    resources  = ["pods", "services", "deployments", "replicasets", "configmaps", "horizontalpodautoscalers", "ingresses"]
    verbs      = ["get", "list", "watch", "create", "update", "patch", "delete"]
  }
}

resource "kubernetes_role_binding" "team_developer" {
  for_each = toset(var.tenant_teams)

  metadata {
    name      = "${each.key}-developer-binding"
    namespace = kubernetes_namespace.tenants[each.key].metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role.team_developer[each.key].metadata[0].name
  }

  subject {
    kind      = "Group"
    name      = "hrs-${each.key}-engineers"
    api_group = "rbac.authorization.k8s.io"
  }
}
