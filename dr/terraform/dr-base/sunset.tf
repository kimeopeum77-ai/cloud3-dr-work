# 프로젝트 종료 예약 — sunset_at(KST)에 DRS 복제를 끊어 비용을 멈추고, 전체 삭제를 메일(dr-alerts)로 알린다
# 이틀 전에 미리 알림. 전체 삭제는 되돌릴 수 없어 자동으로 하지 않는다 — 계정 주인이 dr/teardown.sh 로 한다
# 미루려면 sunset_at 을 바꿔 다시 적용한다

data "archive_file" "sunset" {
  type        = "zip"
  source_file = "${path.module}/sunset/sunset.py"
  output_path = "${path.module}/.build/sunset.zip"
}

resource "aws_iam_role" "sunset_fn" {
  name = "dr-sunset-fn"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "lambda.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy" "sunset_fn" {
  role = aws_iam_role.sunset_fn.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["drs:DescribeSourceServers", "drs:DisconnectSourceServer", "drs:DeleteSourceServer"], Resource = "*" },
      { Effect = "Allow", Action = "sns:Publish", Resource = aws_sns_topic.alerts.arn },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.sunset.arn}:*" }
    ]
  })
}

resource "aws_cloudwatch_log_group" "sunset" {
  name              = "/aws/lambda/dr-sunset"
  retention_in_days = 30
}

resource "aws_lambda_function" "sunset" {
  function_name    = "dr-sunset"
  role             = aws_iam_role.sunset_fn.arn
  runtime          = "python3.12"
  handler          = "sunset.handler"
  filename         = data.archive_file.sunset.output_path
  source_code_hash = data.archive_file.sunset.output_base64sha256
  timeout          = 300
  environment {
    variables = { TOPIC_ARN = aws_sns_topic.alerts.arn, SUNSET_AT = var.sunset_at }
  }
  depends_on = [aws_cloudwatch_log_group.sunset]
}

resource "aws_iam_role" "sunset_scheduler" {
  name = "dr-sunset-scheduler"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow", Action = "sts:AssumeRole", Principal = { Service = "scheduler.amazonaws.com" },
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.me.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "sunset_scheduler" {
  role = aws_iam_role.sunset_scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = aws_lambda_function.sunset.arn }]
  })
}

locals {
  sunset_runs = {
    # 이틀 전 알림 · 종료 — 시각은 KST
    dr-sunset-notice = { at = timeadd("${var.sunset_at}Z", "-48h"), mode = "notice" }
    dr-sunset        = { at = "${var.sunset_at}Z", mode = "sunset" }
  }
}

resource "aws_scheduler_schedule" "sunset" {
  for_each                     = local.sunset_runs
  name                         = each.key
  schedule_expression          = "at(${trimsuffix(each.value.at, "Z")})"
  schedule_expression_timezone = "Asia/Seoul"
  flexible_time_window { mode = "OFF" }
  target {
    arn      = aws_lambda_function.sunset.arn
    role_arn = aws_iam_role.sunset_scheduler.arn
    input    = jsonencode({ mode = each.value.mode })
    retry_policy { maximum_retry_attempts = 3 }
  }
}
