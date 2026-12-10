output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_id" {
  value = module.vpc.public_subnet_id
}

output "private_subnet_id" {
  value = module.vpc.private_subnet_id
}

output "igw_id" {
  value = module.vpc.igw_id
}

output "default_sg_id" {
  value = module.vpc.default_sg_id
}

# ── NAT ──
output "nat_gateway_id" {
  value = module.nat.nat_gateway_id
}

output "nat_public_ip" {
  value = module.nat.nat_public_ip
}

# ── Route Tables ──
output "public_route_table_id" {
  value = module.route_tables.public_route_table_id
}

output "private_route_table_id" {
  value = module.route_tables.private_route_table_id
}

# ── Security Groups ──
output "public_sg_id" {
  value = module.security_groups.public_sg_id
}

output "private_sg_id" {
  value = module.security_groups.private_sg_id
}

# ── EC2 ──
output "public_instance_public_ip" {
  value = module.ec2.public_instance_public_ip
}

output "private_instance_private_ip" {
  value = module.ec2.private_instance_private_ip
}

output "ssh_public" {
  value = "ssh -i ~/.ssh/lab1-key ec2-user@${module.ec2.public_instance_public_ip}"
}

output "ssh_private_via_bastion" {
  value = "ssh -J ec2-user@${module.ec2.public_instance_public_ip} ec2-user@${module.ec2.private_instance_private_ip}"
}