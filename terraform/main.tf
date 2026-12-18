module "vpc" {
  source = "./modules/vpc"

  name                = var.name
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
}

module "nat" {
  source = "./modules/nat"

  name             = var.name
  public_subnet_id = module.vpc.public_subnet_id

  # NAT can IGW da gan vao VPC truoc
  depends_on = [module.vpc]
}

module "route_tables" {
  source = "./modules/route_tables"

  name              = var.name
  vpc_id            = module.vpc.vpc_id
  igw_id            = module.vpc.igw_id
  nat_gateway_id    = module.nat.nat_gateway_id
  public_subnet_id  = module.vpc.public_subnet_id
  private_subnet_id = module.vpc.private_subnet_id
}

module "security_groups" {
  source = "./modules/security_groups"

  name       = var.name
  vpc_id     = module.vpc.vpc_id
  my_ip_cidr = var.my_ip_cidr
}

module "ec2" {
  source = "./modules/ec2"

  name              = var.name
  instance_type     = var.instance_type
  key_name          = var.key_name
  public_subnet_id  = module.vpc.public_subnet_id
  private_subnet_id = module.vpc.private_subnet_id
  public_sg_id      = module.security_groups.public_sg_id
  private_sg_id     = module.security_groups.private_sg_id

  depends_on = [module.route_tables]
}