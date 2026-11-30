output "job_trusted" { value = aws_glue_job.trusted.name }
output "job_refined" { value = aws_glue_job.refined.name }
output "log_group" { value = aws_cloudwatch_log_group.jobs.name }
output "papel_glue_job" { value = aws_iam_role.glue_job.arn }
