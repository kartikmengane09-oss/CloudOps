output "vpc_id" {
  description = "ID of the DeployPilot VPC."
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet (Nginx reverse proxy)."
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "ID of the private subnet (isolated app server)."
  value       = aws_subnet.private.id
}

output "nginx_security_group_id" {
  description = "Security Group ID attached to the public Nginx instance."
  value       = aws_security_group.nginx.id
}

output "app_security_group_id" {
  description = "Security Group ID attached to the private app instance."
  value       = aws_security_group.app.id
}

output "nginx_public_ip" {
  description = "Static Elastic IP of the public Nginx reverse proxy."
  value       = aws_eip.nginx.public_ip
}

output "app_private_ip" {
  description = "Private IP of the isolated DeployPilot app server (use in Nginx proxy_pass)."
  value       = aws_instance.app.private_ip
}

output "sslip_domain" {
  description = "Free zero-config hostname that resolves to nginx_public_ip and works with Let's Encrypt."
  value       = "${replace(aws_eip.nginx.public_ip, ".", "-")}.sslip.io"
}

output "ssh_nginx_command" {
  description = "SSH directly into the public Nginx/bastion host."
  value       = "ssh -i ~/.ssh/${var.key_name}.pem ubuntu@${aws_eip.nginx.public_ip}"
}

output "ssh_app_proxyjump_command" {
  description = "SSH into the isolated private app server via the public Nginx host."
  value       = "ssh -i ~/.ssh/${var.key_name}.pem -J ubuntu@${aws_eip.nginx.public_ip} ubuntu@${aws_instance.app.private_ip}"
}
