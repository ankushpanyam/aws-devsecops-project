resource "aws_s3_bucket" "cloudtrail" {
  # checkov:skip=CKV_AWS_145:Encrypted with SSE-S3 (AES-256); KMS requires a key policy granting CloudTrail access - planned hardening.
  # checkov:skip=CKV_AWS_18:Access logging would require a separate log bucket; CloudTrail already records S3 API calls on this bucket.
  # checkov:skip=CKV_AWS_144:Cross-region replication not justified for a single-account dev log bucket; versioning and prevent_destroy protect against deletion.
  # checkov:skip=CKV2_AWS_62:No downstream process needs to react to new log files.

  bucket = "ankush-devsecops-cloudtrail-logs-111"

  tags = {
    Name = "Ankush_cloudtrail_bucket"
  }
  lifecycle {
    prevent_destroy = true
  }

}

data "aws_caller_identity" "current" {}

locals {
  cloudtrail_name = "ankush-devsecops-trail"
  cloudtrail_arn  = "arn:aws:cloudtrail:us-east-2:${data.aws_caller_identity.current.account_id}:trail/${local.cloudtrail_name}"
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id


  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSCloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.cloudtrail.arn
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        Sid       = "AWSCloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.cloudtrail.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl"  = "bucket-owner-full-control"
            "aws:SourceArn" = local.cloudtrail_arn
          }
        }
      },
      {
        Sid       = "AWSLogDeliveryAclCheck"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.cloudtrail.arn
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      },
      {
        Sid       = "AWSLogDeliveryWrite"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.cloudtrail.arn}/vpc-flow-logs/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl"      = "bucket-owner-full-control"
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}

resource "aws_cloudtrail" "main" {
  # checkov:skip=CKV_AWS_35:Deferred - logs encrypted with SSE-S3; dedicated CloudTrail KMS key planned as later hardening.
  # checkov:skip=CKV_AWS_252:SNS log-delivery notifications not needed for a single-user project.
  name                          = local.cloudtrail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  cloud_watch_logs_group_arn    = "${aws_cloudwatch_log_group.cloudtrail.arn}:*"
  cloud_watch_logs_role_arn     = aws_iam_role.cloudtrail_cloudwatch.arn

  depends_on = [aws_s3_bucket_policy.cloudtrail]

  tags = {
    Name = "Ankush_cloudtrail"
  }
}

resource "aws_s3_bucket_public_access_block" "cloudtrail" {
  bucket                  = aws_s3_bucket.cloudtrail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}




resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}



resource "aws_s3_bucket_versioning" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id
  versioning_configuration {
    status = "Enabled"
  }
}



resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    id     = "expire-old-state-logs"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 10
    }
    expiration {
      days = 365
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}


resource "aws_flow_log" "main" {
  log_destination      = "${aws_s3_bucket.cloudtrail.arn}/vpc-flow-logs/"
  log_destination_type = "s3"
  traffic_type         = "ALL"
  vpc_id               = aws_vpc.main_vpc.id

  tags = {
    Name = "Ankush_vpc_flow_log"
  }

}


resource "aws_cloudwatch_log_group" "cloudtrail" {
  # checkov:skip=CKV_AWS_158:Deferred - CloudWatch Logs encrypts at rest with AWS-managed keys; dedicated logging KMS key planned with CKV_AWS_35/145.
  name              = "/aws/cloudtrail/ankush-devsecops"
  retention_in_days = "365"

  tags = {
    Name = "Ankush_cloudtrail_logs"
  }
}

resource "aws_iam_role" "cloudtrail_cloudwatch" {
  name = "Ankush_cloudtrail_cloudwatch_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudTrailAssumeRole"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      }
    ]
  })

  tags = {
    Name = "Ankush_cloudtrail_cloudwatch_role"
  }
}

resource "aws_iam_role_policy" "cloudtrail_cloudwatch" {
  name = "Ankush_cloudtrail_cloudwatch_write"
  role = aws_iam_role.cloudtrail_cloudwatch.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowWriteToCloudTrailLogGroup"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.cloudtrail.arn}:*"
      }
    ]
  })
}



resource "aws_sns_topic" "security_alert" {
  # checkov:skip=CKV_AWS_26:Deferred - alarm notifications require a customer-managed KMS key with a CloudWatch key policy; planned with the logging KMS key.

  name = "ankush-devsecops-security-alerts"


}


resource "aws_sns_topic_subscription" "security_alert_email" {
  topic_arn = aws_sns_topic.security_alert.arn
  protocol  = "email"
  endpoint  = var.alert_email
}


resource "aws_cloudwatch_log_metric_filter" "cis" {
  for_each       = local.cis_detections
  name           = each.value.name
  pattern        = each.value.pattern
  log_group_name = aws_cloudwatch_log_group.cloudtrail.name

  metric_transformation {
    name      = each.value.metric
    namespace = "CISBenchmark"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "cis" {
  for_each            = local.cis_detections
  alarm_name          = each.value.name
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = each.value.metric
  namespace           = "CISBenchmark"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = each.value.description
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alert.arn]
}

moved {
  from = aws_cloudwatch_log_metric_filter.root_usage
  to   = aws_cloudwatch_log_metric_filter.cis["root_usage"]
}

moved {
  from = aws_cloudwatch_metric_alarm.root_usage
  to   = aws_cloudwatch_metric_alarm.cis["root_usage"]
}




locals {
  cis_detections = {
    root_usage = {
      name        = "root-account-usage"
      metric      = "RootAccountUsage"
      description = "Root user activity detected"
      pattern     = "{ $.userIdentity.type = \"Root\" && $.userIdentity.invokedBy NOT EXISTS && $.eventType != \"AwsServiceEvent\" }"
    }
    cloudtrail_changes = {
      name        = "cloudtrail-changes"
      metric      = "CloudTrailChanges"
      description = "CloudTrail trail was created, updated, deleted, started, or stopped"
      pattern     = "{ ($.eventName = CreateTrail) || ($.eventName = UpdateTrail) || ($.eventName = DeleteTrail) || ($.eventName = StartLogging) || ($.eventName = StopLogging) }"
    }
    iam_policy_changes = {
      name        = "iam-policy-changes"
      metric      = "IAMPolicyChanges"
      description = "IAM policy was created, changed, attached, or detached"
      pattern     = "{ ($.eventName = DeleteGroupPolicy) || ($.eventName = DeleteRolePolicy) || ($.eventName = DeleteUserPolicy) || ($.eventName = PutGroupPolicy) || ($.eventName = PutRolePolicy) || ($.eventName = PutUserPolicy) || ($.eventName = CreatePolicy) || ($.eventName = DeletePolicy) || ($.eventName = CreatePolicyVersion) || ($.eventName = DeletePolicyVersion) || ($.eventName = AttachRolePolicy) || ($.eventName = DetachRolePolicy) || ($.eventName = AttachUserPolicy) || ($.eventName = DetachUserPolicy) || ($.eventName = AttachGroupPolicy) || ($.eventName = DetachGroupPolicy) }"
    }
    security_group_changes = {
      name        = "security-group-changes"
      metric      = "SecurityGroupChanges"
      description = "Security group was created, deleted, or had rules changed"
      pattern     = "{ ($.eventName = AuthorizeSecurityGroupIngress) || ($.eventName = AuthorizeSecurityGroupEgress) || ($.eventName = RevokeSecurityGroupIngress) || ($.eventName = RevokeSecurityGroupEgress) || ($.eventName = CreateSecurityGroup) || ($.eventName = DeleteSecurityGroup) }"
    }
    console_login_failures = {
      name        = "console-login-failures"
      metric      = "ConsoleLoginFailures"
      description = "Failed AWS console sign-in attempt"
      pattern     = "{ ($.eventName = ConsoleLogin) && ($.errorMessage = \"Failed authentication\") }"
    }
  }
}

