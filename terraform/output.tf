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