# ------------------------------------------------------------------------------
# CloudWatch Alarms with Anti-Flapping + EventBridge -> SNS -> Slack / Teams
# Naming Convention: [EC2-backend-high-cpu], [EC2-ai-high-cpu], [RDS-primary-high-cpu]
# False-Alarm Mitigation: 5 x 1-min periods, 4 datapoints required (2-min spikes ignored)
# ------------------------------------------------------------------------------
resource "aws_kms_key" "alerts" {
  description             = "KMS key for CloudWatch/EventBridge SNS alerts"
  deletion_window_in_days = 30
  enable_key_rotation     = true
}

resource "aws_kms_key_policy" "alerts" {
  key_id = aws_kms_key.alerts.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowEventsToSNS"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = ["kms:GenerateDataKey*", "kms:Decrypt"]
        Resource  = "*"
      }
    ]
  })
}

resource "aws_sns_topic" "high_alerts" {
  name              = "hrs-platform-high-alerts"
  kms_master_key_id = aws_kms_key.alerts.id
}

resource "aws_cloudwatch_metric_alarm" "ec2_backend_high_cpu" {
  alarm_name          = "[EC2-backend-high-cpu]"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 5
  datapoints_to_alarm = 4 # Requires >=4 mins out of 5; ignores 2-min spikes
  metric_name         = "node_cpu_utilization"
  namespace           = "ContainerInsights"
  period              = 60
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Sustained high CPU (>80% for 4/5 mins) on Backend API nodes"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = "hrs-platform-prod"
  }
}

resource "aws_cloudwatch_metric_alarm" "ec2_ai_high_cpu" {
  alarm_name          = "[EC2-ai-high-cpu]"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 5
  datapoints_to_alarm = 4
  metric_name         = "pod_cpu_utilization"
  namespace           = "ContainerInsights"
  period              = 60
  statistic           = "Average"
  threshold           = 85
  alarm_description   = "Sustained high CPU (>85% for 4/5 mins) on AI Inference pods"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = "hrs-platform-prod"
    Service     = "ai-service"
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_primary_high_cpu" {
  alarm_name          = "[RDS-primary-high-cpu]"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 5
  datapoints_to_alarm = 4
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Sustained high CPU on RDS Primary PostgreSQL"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = "hrs-platform-prod-pg"
  }
}

# Single EventBridge Rule: Route Continuous CloudWatch ALARM State Changes to SNS (Slack/Teams)
resource "aws_cloudwatch_event_rule" "alarm_to_chat" {
  name        = "hrs-cloudwatch-alarm-to-slack-teams"
  description = "Forward sustained CloudWatch ALARM state changes via EventBridge"

  event_pattern = jsonencode({
    source      = ["aws.cloudwatch"]
    detail-type = ["CloudWatch Alarm State Change"]
    detail = {
      state = {
        value = ["ALARM"]
      }
      alarmName = [
        "[EC2-backend-high-cpu]",
        "[EC2-ai-high-cpu]",
        "[RDS-primary-high-cpu]"
      ]
    }
  })
}

resource "aws_cloudwatch_event_target" "alarm_sns" {
  rule      = aws_cloudwatch_event_rule.alarm_to_chat.name
  target_id = "SendToHighAlertsSNS"
  arn       = aws_sns_topic.high_alerts.arn
}
