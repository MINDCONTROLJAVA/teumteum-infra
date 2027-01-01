output "vpc_id" {
  description = "Cold DR VPC ID."
  value       = aws_vpc.dr.id
}

output "public_subnet_id" {
  description = "Public Subnet ID."
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "Private Subnet ID."
  value       = aws_subnet.private.id
}

output "public_ec2_instance_id" {
  description = "Public NAT/Nginx EC2 Instance ID (for AWS SSM Session Manager)."
  value       = aws_instance.public_nat_nginx.id
}

output "public_ec2_public_ip" {
  description = "Public IP of NAT/Nginx EC2 (target for Cloudflare DNS DR failover)."
  value       = aws_instance.public_nat_nginx.public_ip
}

output "public_ec2_private_ip" {
  description = "Private IP of Public NAT/Nginx EC2."
  value       = aws_instance.public_nat_nginx.private_ip
}

output "private_ec2_instance_id" {
  description = "Private k3s EC2 Instance ID (for AWS SSM Session Manager)."
  value       = aws_instance.private_k3s.id
}

output "private_ec2_private_ip" {
  description = "Private IP of Private k3s EC2 (Nginx upstream target)."
  value       = aws_instance.private_k3s.private_ip
}

output "github_actions_role_arn" {
  description = "IAM Role ARN assumed by GitHub Actions via OIDC."
  value       = aws_iam_role.github_actions.arn
}

output "ssm_connect_commands" {
  description = "Helper commands to open SSM sessions without SSH port 22."
  value = {
    public_nat_nginx = "aws ssm start-session --region ${var.aws_region} --target ${aws_instance.public_nat_nginx.id}"
    private_k3s      = "aws ssm start-session --region ${var.aws_region} --target ${aws_instance.private_k3s.id}"
  }
}
