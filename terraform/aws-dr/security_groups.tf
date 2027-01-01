# Security Group for Public EC2 (Linux NAT Instance + Nginx Reverse Proxy)
# - Port 22 (SSH) is intentionally NOT opened anywhere. Access is strictly via AWS SSM.
# - External ingress is limited to HTTP (80) and HTTPS (443).
# - Internal ingress from Private Subnet is allowed solely for NAT forwarding.
resource "aws_security_group" "public_nat_nginx" {
  name        = "${var.project_name}-${var.environment}-public-nat-nginx-sg"
  description = "Public NAT + Nginx EC2 SG (80/443 external, NAT from private subnet, NO SSH 22)"
  vpc_id      = aws_vpc.dr.id

  ingress {
    description = "HTTP from allowed edge/web CIDRs"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = var.allowed_web_cidrs
  }

  ingress {
    description = "HTTPS from allowed edge/web CIDRs"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = var.allowed_web_cidrs
  }

  ingress {
    description = "NAT forwarding traffic from Private Subnet (HTTPS/DNS/NTP/Tailscale)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.private_subnet_cidr]
  }

  egress {
    description = "Outbound Internet and VPC traffic for NAT, Nginx upstream, and SSM"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-public-nat-nginx-sg"
  }
}

# Security Group for Private EC2 (Single-node k3s)
# - Port 22 (SSH) is intentionally NOT opened. Access is strictly via AWS SSM.
# - Ingress allowed ONLY from Public Nginx EC2 SG on HTTP/HTTPS ingress ports.
resource "aws_security_group" "private_k3s" {
  name        = "${var.project_name}-${var.environment}-private-k3s-sg"
  description = "Private k3s EC2 SG (internal ingress from Public Nginx SG only, NO SSH 22)"
  vpc_id      = aws_vpc.dr.id

  ingress {
    description     = "HTTP reverse-proxy traffic from Public Nginx EC2"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.public_nat_nginx.id]
  }

  ingress {
    description     = "HTTPS reverse-proxy traffic from Public Nginx EC2"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.public_nat_nginx.id]
  }

  egress {
    description = "Outbound via Public NAT Instance (SSM, Cloudflare R2, Tailscale, container registries)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-private-k3s-sg"
  }
}
