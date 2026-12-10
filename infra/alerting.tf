# Serverless incident handling: node CPU > 75% -> CloudWatch alarm -> Lambda (invoked directly)
# -> one row in DynamoDB (transcoder-incidents) + a JSON report in s3://<bucket>/incidents/
resource "aws_dynamodb_table" "incidents" {
  name         = "transcoder-incidents"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"
  attribute {
    name = "id"
    type = "S"
  }
}

data "archive_file" "incident" {
  type        = "zip"
  source_file = "${path.module}/lambda/incident.py"
  output_path = "${path.module}/.build/incident.zip"
}

resource "aws_lambda_function" "incident" {
  function_name    = "transcoder-incident"
  role             = data.aws_iam_role.lab.arn # Learner Lab: can't create a role
  runtime          = "python3.13"
  handler          = "incident.handler"
  filename         = data.archive_file.incident.output_path
  source_code_hash = data.archive_file.incident.output_base64sha256
  timeout          = 10
  environment {
    variables = { TABLE = aws_dynamodb_table.incidents.name, BUCKET = local.bucket }
  }
}

resource "aws_lambda_permission" "alarm" {
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.incident.function_name
  principal     = "lambda.alarms.cloudwatch.amazonaws.com"
  source_arn    = aws_cloudwatch_metric_alarm.node_cpu.arn
}

# the node is a Spot instance that can be replaced, so watch the node group's Auto Scaling group, not an instance id
resource "aws_cloudwatch_metric_alarm" "node_cpu" {
  alarm_name          = "transcoder-node-cpu-high"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = aws_eks_node_group.main.resources[0].autoscaling_groups[0].name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 75
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_lambda_function.incident.arn]
  ok_actions          = [aws_lambda_function.incident.arn]
}

output "alarm_test_command" {
  value = "aws cloudwatch set-alarm-state --alarm-name ${aws_cloudwatch_metric_alarm.node_cpu.alarm_name} --state-value ALARM --state-reason test"
}
