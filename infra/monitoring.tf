# Two complementary layers:
#  1. Lightsail metric alarms (CPU, status check, burst capacity) — free, but
#     they notify through Lightsail *contact methods*, not SNS, and Terraform's
#     AWS provider has no Lightsail-alarm resource → a tiny CloudFormation
#     stack (AWS::Lightsail::Alarm) does it. Prereq: a VERIFIED e-mail contact
#     method in this region (see var.enable_lightsail_alarms).
#  2. A Route 53 HTTPS health check on the console URL + CloudWatch alarm → SNS
#     e-mail (us-east-1, where health-check metrics live). This is the alert
#     that catches "instance fine, app dead" (e.g. the pyarrow-25 segfault).

resource "aws_cloudformation_stack" "lightsail_alarms" {
  count = var.enable_lightsail_alarms ? 1 : 0
  name  = "${var.name_prefix}-lightsail-alarms"

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Lightsail metric alarms for the Pronatura console (managed by Terraform)"
    Resources = {
      CpuHigh = {
        Type = "AWS::Lightsail::Alarm"
        Properties = {
          AlarmName             = "${local.instance_name}-cpu-high"
          MonitoredResourceName = aws_lightsail_instance.console.name
          MetricName            = "CPUUtilization"
          ComparisonOperator    = "GreaterThanOrEqualToThreshold"
          Threshold             = 90
          EvaluationPeriods     = 3 # 3 × 5-min datapoints = sustained 15 min
          ContactProtocols      = ["Email"]
          NotificationTriggers  = ["ALARM"]
        }
      }
      StatusCheckFailed = {
        Type = "AWS::Lightsail::Alarm"
        Properties = {
          AlarmName             = "${local.instance_name}-status-check"
          MonitoredResourceName = aws_lightsail_instance.console.name
          MetricName            = "StatusCheckFailed"
          ComparisonOperator    = "GreaterThanOrEqualToThreshold"
          Threshold             = 1
          EvaluationPeriods     = 2
          ContactProtocols      = ["Email"]
          NotificationTriggers  = ["ALARM"]
        }
      }
      # Burstable instance ran out of CPU credits → everything crawls. This is
      # the early warning that the bundle is undersized.
      BurstCapacityLow = {
        Type = "AWS::Lightsail::Alarm"
        Properties = {
          AlarmName             = "${local.instance_name}-burst-capacity-low"
          MonitoredResourceName = aws_lightsail_instance.console.name
          MetricName            = "BurstCapacityPercentage"
          ComparisonOperator    = "LessThanOrEqualToThreshold"
          Threshold             = 10
          EvaluationPeriods     = 3
          ContactProtocols      = ["Email"]
          NotificationTriggers  = ["ALARM"]
        }
      }
    }
  })
}

resource "aws_route53_health_check" "console" {
  count             = var.enable_uptime_alarm ? 1 : 0
  fqdn              = var.console_domain
  type              = "HTTPS"
  port              = 443
  resource_path     = "/_stcore/health" # Streamlit's health endpoint, proxied by Caddy
  request_interval  = 30
  failure_threshold = 3

  tags = {
    Name = "${var.name_prefix}-health"
  }
}

resource "aws_sns_topic" "alerts_use1" {
  count    = var.enable_uptime_alarm ? 1 : 0
  provider = aws.use1
  name     = "${var.name_prefix}-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  count     = var.enable_uptime_alarm ? 1 : 0
  provider  = aws.use1
  topic_arn = aws_sns_topic.alerts_use1[0].arn
  protocol  = "email"
  endpoint  = var.alert_email # sends a confirmation mail — must be accepted
}

resource "aws_cloudwatch_metric_alarm" "console_down" {
  count               = var.enable_uptime_alarm ? 1 : 0
  provider            = aws.use1
  alarm_name          = "${var.name_prefix}-https-down"
  alarm_description   = "The console stopped answering https://${var.console_domain}/_stcore/health"
  namespace           = "AWS/Route53"
  metric_name         = "HealthCheckStatus"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  dimensions = {
    HealthCheckId = aws_route53_health_check.console[0].id
  }

  alarm_actions = [aws_sns_topic.alerts_use1[0].arn]
  ok_actions    = [aws_sns_topic.alerts_use1[0].arn]
}
