# Latest Ubuntu 24.04 LTS ARM64 AMI (Canonical official owner ID: 099720109477)
# Ships with amazon-ssm-agent snap pre-installed for zero-SSH SSM access.
data "aws_ami" "ubuntu_arm64" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-arm64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["arm64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# Public EC2: t4g.micro (ARM64) - Linux NAT Instance + Nginx Reverse Proxy
# -----------------------------------------------------------------------------
resource "aws_instance" "public_nat_nginx" {
  ami                         = data.aws_ami.ubuntu_arm64.id
  instance_type               = var.public_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.public_nat_nginx.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  associate_public_ip_address = true

  # REQUIRED for Linux NAT Instance packet forwarding
  source_dest_check = false

  # Ensure IP forwarding + NAT MASQUERADE come up immediately during boot so
  # Private EC2 can register with SSM before Ansible runs.
  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    cat <<SYSCTL >/etc/sysctl.d/99-nat-forward.conf
    net.ipv4.ip_forward = 1
    SYSCTL
    sysctl --system
    IFACE=$(ip route show default | awk '/default/ {print $5; exit}')
    iptables -t nat -C POSTROUTING -s ${var.private_subnet_cidr} -o "$IFACE" -j MASQUERADE 2>/dev/null || \
      iptables -t nat -A POSTROUTING -s ${var.private_subnet_cidr} -o "$IFACE" -j MASQUERADE
    systemctl enable --now snap.amazon-ssm-agent.amazon-ssm-agent.service || true
  EOF

  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.public_root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  monitoring = false

  tags = {
    Name = "${var.project_name}-${var.environment}-public-nat-nginx"
    Tier = "public"
    Arch = "arm64"
  }
}

# -----------------------------------------------------------------------------
# Private EC2: t4g.medium (ARM64) - Single-node k3s (Control Plane + Worker)
# -----------------------------------------------------------------------------
resource "aws_instance" "private_k3s" {
  ami                         = data.aws_ami.ubuntu_arm64.id
  instance_type               = var.private_instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.private_k3s.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  associate_public_ip_address = false

  # Ensure NAT route is created before Private EC2 boots and registers with SSM
  depends_on = [aws_route.private_nat_instance]

  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    systemctl enable --now snap.amazon-ssm-agent.amazon-ssm-agent.service || true
  EOF

  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.private_root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  monitoring = false

  tags = {
    Name = "${var.project_name}-${var.environment}-private-k3s"
    Tier = "private"
    Arch = "arm64"
  }
}
