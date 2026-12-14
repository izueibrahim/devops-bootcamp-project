output "web_public_ip" {
  description = "Elastic IP of the web server (point web.<domain> here)"
  value       = aws_eip.web.public_ip
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "instance_ids" {
  description = "Use with: aws ssm start-session --target <id>"
  value = {
    web        = aws_instance.web.id
    controller = aws_instance.controller.id
    monitoring = aws_instance.monitoring.id
  }
}

output "private_ips" {
  value = {
    web        = aws_instance.web.private_ip
    controller = aws_instance.controller.private_ip
    monitoring = aws_instance.monitoring.private_ip
  }
}
