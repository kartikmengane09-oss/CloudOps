# ==============================================================================
# Security Groups — Least-Privilege Network Isolation
#
#   nginx_sg (public subnet):
#     - Inbound:  80/tcp (HTTP / ACME), 443/tcp (HTTPS), 22/tcp (restricted IP)
#     - Outbound: all
#
#   app_sg (private subnet):
#     - Inbound:  3000/tcp ONLY from nginx_sg
#                 22/tcp   ONLY from nginx_sg (SSH ProxyJump)
#     - Outbound: all (for apt/npm, S3, CloudWatch via NAT Gateway)
# ==============================================================================

resource "aws_security_group" "nginx" {
  name        = "${var.project_name}-nginx-sg"
  description = "Public reverse proxy: allow HTTP/HTTPS and restricted SSH only."
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP (redirect to HTTPS + Let's Encrypt ACME challenge)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH from admin IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  egress {
    description = "Allow outbound traffic (private app proxy, apt, certbot)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-nginx-sg"
  }
}

resource "aws_security_group" "app" {
  name        = "${var.project_name}-app-sg"
  description = "Private app server: accept app port and SSH only from nginx_sg."
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Node.js app traffic strictly from Nginx SG"
    from_port       = var.app_port
    to_port         = var.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.nginx.id]
  }

  ingress {
    description     = "SSH ProxyJump strictly from Nginx/bastion SG"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.nginx.id]
  }

  egress {
    description = "Allow outbound traffic via NAT Gateway"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-app-sg"
  }
}
